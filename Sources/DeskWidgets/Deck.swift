import SwiftUI

/// The things the widget can show. Each one is a widget in the row, with its own drop-down.
enum Module: String, CaseIterable, Identifiable {
    case clock
    case timer
    case ip

    var id: String { rawValue }

    var title: String {
        switch self {
        case .clock: return "Clock"
        case .timer: return "Timer"
        case .ip: return "IP"
        }
    }

    /// How many panels this module shows in its drop-down.
    var panelCount: Int {
        switch self {
        case .clock: return 1   // time zones (no way to open it yet)
        case .timer: return 0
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

    init() {
        let saved = (UserDefaults.standard.stringArray(forKey: "modules") ?? [])
            .compactMap(Module.init(rawValue:))
        enabled = saved.isEmpty ? Set(Module.allCases) : Set(saved)
    }

    /// The switched-on modules, in a fixed order (top to bottom when first placed).
    var modules: [Module] { Module.allCases.filter { enabled.contains($0) } }

    /// Panels currently shown under a module's widget (0 while the drop-down is closed).
    func panelCount(for module: Module) -> Int { isOpen ? module.panelCount : 0 }

    func toggleDropDown() { isOpen.toggle() }

    /// Switches a module on or off. At least one module always stays on.
    func setEnabled(_ module: Module, _ on: Bool) {
        var next = enabled
        if on { next.insert(module) } else { next.remove(module) }
        guard !next.isEmpty else { return }
        enabled = next
        UserDefaults.standard.set(modules.map(\.rawValue), forKey: "modules")
    }
}
