import SwiftUI

/// The faces the Clock can wear, full size or minimized to its dial.
enum ClockStyle: String, CaseIterable {
    case analog
    case orbit

    var title: String {
        switch self {
        case .analog: return "Analog"
        case .orbit: return "Orbit"
        }
    }
}

/// User choices that are remembered between launches.
@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    /// Semi-transparent, blurred "glass" look instead of the solid dark panel.
    @Published var glass: Bool {
        didSet { defaults.set(glass, forKey: "glass") }
    }

    @Published var clockStyle: ClockStyle {
        didSet { defaults.set(clockStyle.rawValue, forKey: "clockStyle") }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        glass = defaults.bool(forKey: "glass")
        clockStyle = defaults.string(forKey: "clockStyle").flatMap(ClockStyle.init(rawValue:)) ?? .analog
    }
}
