import Foundation

/// Focus and break phases in rounds, on a `TimerState` of its own. When a phase ends the next one
/// starts by itself, with one chime and a notification.
@MainActor
final class PomodoroState: ObservableObject {
    enum Phase {
        case focus, shortBreak, longBreak

        /// Short enough to sit under the ring.
        var label: String {
            switch self {
            case .focus: return "FOCUS"
            case .shortBreak: return "BREAK"
            case .longBreak: return "LONG"
            }
        }
    }

    /// The lengths (in minutes) and round counts offered in the right-click menu.
    enum Choices {
        static let focus = [15, 20, 25, 30, 45, 50]
        static let shortBreak = [3, 5, 10, 15]
        static let longBreak = [10, 15, 20, 30]
        static let rounds = [2, 3, 4, 5, 6]
    }

    private enum Key {
        static let focus = "pomodoro.focus"
        static let shortBreak = "pomodoro.shortBreak"
        static let longBreak = "pomodoro.longBreak"
        static let rounds = "pomodoro.rounds"
        static let done = "pomodoro.done"
        static let doneDay = "pomodoro.doneDay"
    }

    /// The countdown of the current phase.
    let timer: TimerState

    @Published private(set) var phase = Phase.focus
    /// Which focus of the cycle this is (1 to `rounds`); a break keeps the number of the focus before it.
    @Published private(set) var round = 1

    /// A new length applies from the next phase.
    @Published var focusMinutes: Int { didSet { defaults.set(focusMinutes, forKey: Key.focus) } }
    @Published var shortBreakMinutes: Int { didSet { defaults.set(shortBreakMinutes, forKey: Key.shortBreak) } }
    @Published var longBreakMinutes: Int { didSet { defaults.set(longBreakMinutes, forKey: Key.longBreak) } }
    /// Focus phases before the long break.
    @Published var rounds: Int { didSet { defaults.set(rounds, forKey: Key.rounds) } }

    private let defaults: UserDefaults
    private let now: () -> Date
    private let chime: @MainActor () -> Void
    private let notify: @MainActor (_ title: String, _ body: String) -> Void

    init(defaults: UserDefaults = .standard,
         timer: TimerState? = nil,
         now: @escaping () -> Date = { Date() },
         chime: @escaping @MainActor () -> Void = { TimerState.chime() },
         notify: @escaping @MainActor (String, String) -> Void = { TimerState.notify(title: $0, body: $1) }) {
        self.defaults = defaults
        self.now = now
        self.chime = chime
        self.notify = notify
        func saved(_ key: String, or fallback: Int) -> Int {
            (defaults.object(forKey: key) as? Int).map { max(1, $0) } ?? fallback
        }
        focusMinutes = saved(Key.focus, or: 25)
        shortBreakMinutes = saved(Key.shortBreak, or: 5)
        longBreakMinutes = saved(Key.longBreak, or: 15)
        rounds = saved(Key.rounds, or: 4)
        self.timer = timer ?? TimerState()
        self.timer.onFinish = { [weak self] in self?.phaseEnded() }
    }

    /// `round`, kept within the total if that was lowered during a cycle.
    var shownRound: Int { min(round, rounds) }

    /// Focus phases run to the end today.
    var todayCount: Int {
        defaults.string(forKey: Key.doneDay) == today ? defaults.integer(forKey: Key.done) : 0
    }

    /// Seconds to show: what is left, or while idle the length of the focus to come.
    func shownRemaining(at date: Date = Date()) -> TimeInterval {
        timer.status == .idle ? TimeInterval(focusMinutes * 60) : timer.remaining(at: date)
    }

    // MARK: Controls

    func start() {
        guard timer.status == .idle else { return }
        startPhase()
    }

    func pause() { timer.pause() }

    func resume() { timer.resume() }

    /// Moves on to the next phase at once. A skipped focus does not count for today.
    func skip() {
        guard timer.status != .idle else { return }
        advance()
        startPhase()
    }

    /// Back to idle, at the first round. Today's count stays.
    func stop() {
        timer.cancel()
        phase = .focus
        round = 1
    }

    // MARK: Phases

    private func startPhase() {
        switch phase {
        case .focus:      timer.start(minutes: focusMinutes)
        case .shortBreak: timer.start(minutes: shortBreakMinutes)
        case .longBreak:  timer.start(minutes: longBreakMinutes)
        }
    }

    private func advance() {
        switch phase {
        case .focus:
            phase = round >= rounds ? .longBreak : .shortBreak
        case .shortBreak:
            phase = .focus
            round += 1
        case .longBreak:
            phase = .focus
            round = 1
        }
    }

    private func phaseEnded() {
        if phase == .focus { countFocus() }
        advance()
        // Start first: starting stops whatever sound is playing.
        startPhase()
        chime()
        switch phase {
        case .focus:      notify("Back to focus", "\(focusMinutes) min of focus, round \(shownRound) of \(rounds).")
        case .shortBreak: notify("Break time", "\(shortBreakMinutes) min break.")
        case .longBreak:  notify("Long break", "\(longBreakMinutes) min break.")
        }
    }

    private func countFocus() {
        let count = todayCount + 1
        objectWillChange.send()
        defaults.set(count, forKey: Key.done)
        defaults.set(today, forKey: Key.doneDay)
    }

    private var today: String {
        let day = Calendar.current.dateComponents([.year, .month, .day], from: now())
        return "\(day.year ?? 0)-\(day.month ?? 0)-\(day.day ?? 0)"
    }
}
