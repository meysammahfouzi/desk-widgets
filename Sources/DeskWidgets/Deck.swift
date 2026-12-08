import SwiftUI

/// The things the widget can show. Each one is a page of the widget with its own drop-down.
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

/// Which modules are switched on, which page is showing and whether the drop-down is open.
/// The choice of modules and the current page are remembered between launches.
@MainActor
final class DeckState: ObservableObject {
    @Published private(set) var enabled: Set<Module>
    @Published private(set) var page: Module
    @Published private(set) var isOpen = false

    init() {
        let saved = (UserDefaults.standard.stringArray(forKey: "modules") ?? [])
            .compactMap(Module.init(rawValue:))
        let set = saved.isEmpty ? Set(Module.allCases) : Set(saved)
        enabled = set

        let savedPage = UserDefaults.standard.string(forKey: "page").flatMap(Module.init(rawValue:))
        if let savedPage, set.contains(savedPage) {
            page = savedPage
        } else {
            page = Module.allCases.first { set.contains($0) } ?? .clock
        }
    }

    /// The switched-on modules, in a fixed order.
    var modules: [Module] { Module.allCases.filter { enabled.contains($0) } }

    /// Panels currently shown under the widget (0 while the drop-down is closed).
    var panelCount: Int { isOpen ? page.panelCount : 0 }

    func select(_ module: Module) {
        guard enabled.contains(module), module != page else { return }
        page = module
        UserDefaults.standard.set(module.rawValue, forKey: "page")
    }

    func toggleDropDown() { isOpen.toggle() }

    /// Switches a module on or off. At least one module always stays on.
    func setEnabled(_ module: Module, _ on: Bool) {
        var next = enabled
        if on { next.insert(module) } else { next.remove(module) }
        guard !next.isEmpty else { return }
        enabled = next
        UserDefaults.standard.set(modules.map(\.rawValue), forKey: "modules")
        if !next.contains(page), let first = modules.first {
            page = first
            UserDefaults.standard.set(first.rawValue, forKey: "page")
        }
    }
}
