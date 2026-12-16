import CoreGraphics
import Foundation

/// The sizes of the right-click **Size** menu, which the magnifier buttons step through.
enum SizeSteps {
    static let steps: [Double] = [0.3, 0.4, 0.5, 0.75, 1.0, 1.25, 1.5, 2.0]
    /// How close a size must be to a step to count as being on it.
    static let tolerance = 0.02

    /// The first step above `scale`, or nil at the top.
    static func next(after scale: Double) -> Double? {
        steps.first { $0 > scale + tolerance }
    }

    /// The first step below `scale`, or nil at the bottom.
    static func previous(before scale: Double) -> Double? {
        steps.last { $0 < scale - tolerance }
    }
}

/// The sizes remembered for one widget, one for each of its two forms.
struct SavedSizes: Equatable {
    let full: CGFloat
    let small: CGFloat

    static func key(_ module: Module, compact: Bool) -> String {
        "scale.\(module.rawValue)" + (compact ? ".compact" : "")
    }

    /// A small size never chosen starts as the full one, and is saved there and then,
    /// so that resizing the full widget later does not change it.
    static func load(_ module: Module, from defaults: UserDefaults) -> SavedSizes {
        func saved(_ key: String) -> CGFloat? {
            (defaults.object(forKey: key) as? Double).map { PinchScale.range.clamp(CGFloat($0)) }
        }
        // "scale" is the one size all widgets shared before each got its own.
        let full = saved(key(module, compact: false)) ?? saved("scale") ?? 1
        let smallKey = key(module, compact: true)
        if let small = saved(smallKey) { return SavedSizes(full: full, small: small) }
        defaults.set(Double(full), forKey: smallKey)
        return SavedSizes(full: full, small: full)
    }
}

private extension ClosedRange {
    func clamp(_ value: Bound) -> Bound { Swift.min(upperBound, Swift.max(lowerBound, value)) }
}

/// Pinch to zoom: free between 25% and 300%, like dragging an edge.
enum PinchScale {
    static let range: ClosedRange<CGFloat> = 0.25...3

    static func apply(start: CGFloat, magnification: CGFloat) -> CGFloat {
        min(range.upperBound, max(range.lowerBound, start * (1 + magnification)))
    }
}
