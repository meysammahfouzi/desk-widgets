import SwiftUI
import AppKit
import UserNotifications

/// A countdown timer that keeps running while another page is showing.
/// It stores the moment it ends, not a count, so the time stays exact however often the view redraws.
@MainActor
final class TimerState: ObservableObject {
    enum Status { case idle, running, paused, finished }

    @Published private(set) var status: Status = .idle
    /// Length of the current timer, including any minutes added.
    @Published private(set) var total: TimeInterval = 0
    /// When a running timer ends.
    @Published private(set) var endDate: Date?
    /// What was left when a paused timer was paused.
    @Published private(set) var pausedRemaining: TimeInterval = 0

    private var finishTimer: Timer?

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

    private func finish() {
        finishTimer = nil
        endDate = nil
        status = .finished
        playAlert()
        sendNotification()
    }

    /// A short chime, repeated a few times, until the timer is dismissed.
    private func playAlert() {
        for step in 0..<3 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(step) * 1.2) { [weak self] in
                guard self?.status == .finished else { return }
                if let sound = NSSound(named: NSSound.Name("Glass")) {
                    sound.play()
                } else {
                    NSSound.beep()
                }
            }
        }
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
