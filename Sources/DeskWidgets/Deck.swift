import SwiftUI

/// The things the widget can show. Each one is a widget in the row, with its own drop-down.
enum Module: String, CaseIterable, Identifiable {
    case clock
    case timer
    case ip
    case pomodoro

    var id: String { rawValue }

    var title: String {
        switch self {
        case .clock: return "Clock"
        case .timer: return "Timer"
        case .ip: return "IP"
        case .pomodoro: return "Pomodoro"
        }
    }

    /// SF Symbol shown next to the name in the add menu.
    var symbol: String {
        switch self {
        case .clock: return "clock"
        case .timer: return "timer"
        case .ip: return "globe"
        case .pomodoro: return "hourglass"
        }
    }

    /// How many panels this module shows in its drop-down.
    var panelCount: Int {
        switch self {
        case .clock: return 1   // time zones (no way to open it yet)
        case .timer, .pomodoro: return 0
        case .ip: return 1      // public IP vs WebRTC IP
        }
    }
}

/// Which modules are switched on and whether the drop-down is open.
/// The choice of modules is remembered between launches. Every switched-on module is its own window.
@MainActor
final class DeckState: ObservableObject {
    @Published private(set) var enabled: Set<Module>
    @Published private(set) var isOpen = false

    /// The widgets shown in their small form.
    @Published private(set) var compact: Set<Module>
    /// Set when the user drags the Timer's bar away from the Clock.
    @Published private(set) var barUndocked: Bool

    /// Whether the minimized Clock is the analog face rather than digits.
    @Published private(set) var clockDial: Bool

    /// Whether the minimized Timer is a circle rather than a bar.
    @Published private(set) var timerRound: Bool

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = (defaults.stringArray(forKey: "modules") ?? [])
            .compactMap(Module.init(rawValue:))
        enabled = saved.isEmpty ? Set(Module.allCases) : Set(saved)
        compact = Set((defaults.stringArray(forKey: "compactModules") ?? [])
            .compactMap(Module.init(rawValue:)))
        barUndocked = defaults.bool(forKey: "barUndocked")
        clockDial = defaults.bool(forKey: "clockDial")
        timerRound = defaults.bool(forKey: "timerRound")
    }

    /// The switched-on modules, in a fixed order (top to bottom when first placed).
    var modules: [Module] { Module.allCases.filter { enabled.contains($0) } }

    /// The switched-off modules, in the same order.
    var closedModules: [Module] { Module.allCases.filter { !enabled.contains($0) } }

    /// Panels currently shown under a module's widget (0 while the drop-down is closed).
    func panelCount(for module: Module) -> Int {
        isOpen && !compact.contains(module) ? module.panelCount : 0
    }

    /// Switches a widget between its full and small form. A newly made bar docks to the Clock again.
    func setCompact(_ module: Module, _ on: Bool) {
        if on && module == .timer { setBarUndocked(false) }
        if on { compact.insert(module) } else { compact.remove(module) }
        defaults.set(Module.allCases.filter { compact.contains($0) }.map(\.rawValue),
                     forKey: "compactModules")
    }

    /// Minimizes the Clock to digits, or to its analog face.
    func minimizeClock(dial: Bool) {
        clockDial = dial
        defaults.set(dial, forKey: "clockDial")
        setCompact(.clock, true)
    }

    /// Minimizes the Timer to a circle, or to its bar.
    func minimizeTimer(round: Bool) {
        timerRound = round
        defaults.set(round, forKey: "timerRound")
        setCompact(.timer, true)
    }

    /// Whether the module's small form is a circle of the dial's kind. (The flag is always one.)
    func isRound(_ module: Module) -> Bool {
        (module == .clock && clockDial) || (module == .timer && timerRound)
    }

    /// Whether the Timer's bar is attached to the Clock's window.
    var barIsDocked: Bool {
        compact.contains(.timer) && !timerRound && !barUndocked && enabled.contains(.timer) && enabled.contains(.clock)
    }

    func undockBar() { setBarUndocked(true) }

    private func setBarUndocked(_ value: Bool) {
        barUndocked = value
        defaults.set(value, forKey: "barUndocked")
    }

    func toggleDropDown() { isOpen.toggle() }

    /// The widget's cross. Closing the last one quits the app; it stays switched on,
    /// so it is there again at the next launch.
    func close(_ module: Module, quit: () -> Void) {
        if enabled == [module] { quit() } else { setEnabled(module, false) }
    }

    /// Switches a module on or off. At least one module always stays on.
    func setEnabled(_ module: Module, _ on: Bool) {
        var next = enabled
        if on { next.insert(module) } else { next.remove(module) }
        guard !next.isEmpty else { return }
        enabled = next
        defaults.set(modules.map(\.rawValue), forKey: "modules")
    }
}

/// A closed widget is stopped, not just hidden: a closed Timer or Pomodoro is cancelled (so it never
/// chimes later), and the IP lookups run only while the IP widget is open. (The Clock has nothing in the background.)
@MainActor
func syncActivity(enabled: Set<Module>, timer: TimerState, ip: IPState, pomodoro: PomodoroState) {
    if !enabled.contains(.timer) { timer.cancel() }
    if !enabled.contains(.pomodoro) { pomodoro.stop() }
    if enabled.contains(.ip) { ip.start() } else { ip.stop() }
}
