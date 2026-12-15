import CoreGraphics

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

/// Pinch to zoom: free between 25% and 300%, like dragging an edge.
enum PinchScale {
    static let range: ClosedRange<CGFloat> = 0.25...3

    static func apply(start: CGFloat, magnification: CGFloat) -> CGFloat {
        min(range.upperBound, max(range.lowerBound, start * (1 + magnification)))
    }
}
