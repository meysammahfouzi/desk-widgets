import SwiftUI
import AppKit
import UserNotifications

/// A countdown timer that keeps running while another page is showing.
/// It stores the moment it ends, not a count, so the time stays exact however often the view redraws.
@MainActor
final class TimerState: ObservableObject {
    enum Status { case idle, running, paused, finished }

    @Published private(set) var status: Status = .idle {
        didSet { onStatusChange?(status) }
    }
    /// Told once the new status is in place, for the window that sizes itself by it.
    var onStatusChange: ((Status) -> Void)?
    /// Length of the current timer, including any minutes added.
    @Published private(set) var total: TimeInterval = 0
    /// When a running timer ends.
    @Published private(set) var endDate: Date?
    /// What was left when a paused timer was paused.
    @Published private(set) var pausedRemaining: TimeInterval = 0

    private var finishTimer: Timer?
    private var alertTask: Task<Void, Never>?

    /// Seconds between chimes, and how long they go on if nobody stops them.
    private let ringEvery: TimeInterval
    private let ringFor: TimeInterval
    private let ring: @MainActor () -> Void

    private let defaults: UserDefaults

    /// The length last started, which the bar's start button uses.
    var lastMinutes: Int {
        let saved = defaults.integer(forKey: "lastTimerMinutes")
        return saved > 0 ? saved : 5
    }

    /// How many times a finished timer chimes if left alone.
    var ringCount: Int { Int((ringFor / ringEvery).rounded()) }

    init(defaults: UserDefaults = .standard, ringEvery: TimeInterval = 2, ringFor: TimeInterval = 60,
         ring: @escaping @MainActor () -> Void = { TimerState.chime() }) {
        self.defaults = defaults
        self.ringEvery = ringEvery
        self.ringFor = ringFor
        self.ring = ring
    }

    /// Seconds left at the given moment.
    func remaining(at date: Date = Date()) -> TimeInterval {
        switch status {
        case .idle, .finished: return 0
        case .paused:          return pausedRemaining
        case .running:         return max(0, (endDate ?? date).timeIntervalSince(date))
        }
    }

    // MARK: Controls

    func start(minutes: Int) {
        defaults.set(minutes, forKey: "lastTimerMinutes")
        total = TimeInterval(minutes * 60)
        beginRunning(for: total)
        requestNotificationPermission()
    }

    func pause() {
        guard status == .running else { return }
        pausedRemaining = remaining()
        finishTimer?.invalidate()
        finishTimer = nil
        status = .paused
    }

    func resume() {
        guard status == .paused else { return }
        beginRunning(for: pausedRemaining)
    }

    func addMinute() {
        switch status {
        case .running:
            endDate = endDate?.addingTimeInterval(60)
            total += 60
            scheduleFinish()
        case .paused:
            pausedRemaining += 60
            total += 60
        default:
            break
        }
    }

    /// Stops the timer, or clears a finished one.
    func cancel() {
        stopAlert()
        finishTimer?.invalidate()
        finishTimer = nil
        endDate = nil
        total = 0
        pausedRemaining = 0
        status = .idle
    }

    /// Runs a finished timer again with the same length.
    func restart() {
        guard total > 0 else { return }
        beginRunning(for: total)
    }

    // MARK: Running and finishing

    private func beginRunning(for seconds: TimeInterval) {
        stopAlert()
        endDate = Date().addingTimeInterval(seconds)
        status = .running
        scheduleFinish()
    }

    private func scheduleFinish() {
        finishTimer?.invalidate()
        guard let endDate else { return }
        let timer = Timer(fire: endDate, interval: 0, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.finish() }
        }
        RunLoop.main.add(timer, forMode: .common)
        finishTimer = timer
    }

    func finish() {
        finishTimer = nil
        endDate = nil
        status = .finished
        playAlert()
        sendNotification()
    }

    /// Chimes again and again until the timer is dismissed, run again or closed.
    private func playAlert() {
        stopAlert()
        alertTask = Task { [weak self, count = ringCount, every = ringEvery] in
            for _ in 0..<count {
                guard !Task.isCancelled, let self else { return }
                self.ring()
                try? await Task.sleep(nanoseconds: UInt64(every * 1_000_000_000))
            }
        }
    }

    private func stopAlert() {
        alertTask?.cancel()
        alertTask = nil
        Self.sound?.stop()
    }

    private static let sound = NSSound(named: NSSound.Name("Glass"))

    private static func chime() {
        guard let sound else { return NSSound.beep() }
        sound.stop()   // a sound that is still playing ignores play()
        sound.play()
    }

    // MARK: Notifications (only when running as an installed app)

    private var canNotify: Bool { Bundle.main.bundleIdentifier != nil }

    private func requestNotificationPermission() {
        guard canNotify else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func sendNotification() {
        guard canNotify else { return }
        let content = UNMutableNotificationContent()
        content.title = "Timer finished"
        content.body = "\(Int(total / 60)) min are up."
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
