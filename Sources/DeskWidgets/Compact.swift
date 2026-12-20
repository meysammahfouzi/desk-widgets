import SwiftUI

/// Sizes and places for the small form of each widget, in widget points at 100%.
/// Rects use a top-left origin, as SwiftUI does.
enum CompactLayout {
    /// `barWidth` is the Timer's bar width while it is docked to the Clock.
    /// `round` picks the circle form of the Clock (its analog face) or of the Timer.
    static func size(for module: Module, barWidth: CGFloat? = nil, round: Bool = false) -> CGSize {
        switch module {
        case .clock: return round ? CGSize(width: 120, height: 120) : CGSize(width: 188, height: 64)
        case .timer: return round ? CGSize(width: 120, height: 120) : CGSize(width: barWidth ?? 338, height: 32)
        case .ip, .daysUntil: return CGSize(width: 120, height: 120)   // the dial's circle
        }
    }

    /// Half the height makes a capsule (the Timer's bar) or a circle (the IP flag).
    static func cornerRadius(for module: Module, round: Bool = false) -> CGFloat {
        switch module {
        case .clock: return round ? 60 : 20
        case .timer: return round ? 60 : 16
        case .ip, .daysUntil: return 60
        }
    }

    /// The flag circle's third button, at the top: look the address up again.
    static func refreshButtonFrame(scale: CGFloat) -> CGRect {
        let d = HoverControlLayout.diameter(scale: scale)
        return CGRect(x: size(for: .ip).width / 2 - d / 2, y: 28 - d / 2, width: d, height: d)
    }

    /// The flag circle, the analog dial and the round Timer stand on their own: a raised rim and their own shadow,
    /// with no panel behind them and no system shadow.
    static func isBadge(_ module: Module, round: Bool = false) -> Bool {
        module == .ip || module == .daysUntil || round
    }

    /// Room left around such a circle, for its own soft shadow and a smooth edge.
    static let badgeMargin: CGFloat = 4

    /// Where the hover buttons go at a given size: first "expand", then "close".
    /// They grow on a small widget, like the full widget's corner buttons.
    static func buttonFrames(for module: Module, scale: CGFloat, barWidth: CGFloat? = nil,
                             round: Bool = false) -> [CGRect] {
        let end = size(for: .timer, barWidth: barWidth).width
        let d = HoverControlLayout.diameter(scale: scale)
        let centers: [CGPoint]
        switch module {
        case .clock: centers = round
            ? [CGPoint(x: 44, y: 100), CGPoint(x: 76, y: 100)]                  // a row under the hands
            : [CGPoint(x: 166, y: 47), CGPoint(x: 166, y: 17)]                // a column on the right
        case .timer: centers = round
            ? [CGPoint(x: 44, y: 100), CGPoint(x: 76, y: 100)]
            : [CGPoint(x: end - 48, y: 16), CGPoint(x: end - 18, y: 16)]   // at the right end
        case .ip, .daysUntil: centers = [CGPoint(x: 44, y: 100), CGPoint(x: 76, y: 100)]     // a row under the flag
        }
        return centers.map { CGRect(x: $0.x - d / 2, y: $0.y - d / 2, width: d, height: d) }
    }
}

/// How full the Timer's bar is: a row of pills that light from left to right as the time passes.
enum TimerBar {
    /// As many pills as fit a bar of this width, up to the ring's 26.
    static func segmentCount(width: CGFloat) -> Int {
        min(26, max(1, Int((width - 16) / 10)))
    }

    /// A started timer has at least one pill lit, the one that blinks.
    static func litCount(status: TimerState.Status, fill: Double, count: Int) -> Int {
        switch status {
        case .idle:     return 0
        case .finished: return count
        case .running, .paused: return min(count, max(1, Int((fill * Double(count)).rounded(.up))))
        }
    }

    /// While running the newest pill blinks; a finished timer blinks all of them.
    static func isLit(_ index: Int, of lit: Int, status: TimerState.Status, blinkOn: Bool) -> Bool {
        guard index < lit else { return false }
        switch status {
        case .running:  return blinkOn || index < lit - 1
        case .finished: return blinkOn
        default:        return true
        }
    }

    static func fill(status: TimerState.Status, remaining: TimeInterval, total: TimeInterval) -> Double {
        switch status {
        case .idle:     return 0
        case .finished: return 1
        case .running, .paused:
            return total > 0 ? min(1, max(0, 1 - remaining / total)) : 0
        }
    }
}

/// Where the Timer's bar sits when it is docked to the Clock, in screen coordinates
/// (bottom-left origin): under it with the right edges lined up, or above it if there is no room.
enum DockLayout {
    static func origin(clock: CGRect, bar: CGSize, gap: CGFloat, visible: CGRect) -> CGPoint {
        let below = clock.minY - gap - bar.height
        return CGPoint(x: clock.maxX - bar.width,
                       y: below < visible.minY ? clock.maxY + gap : below)
    }
}
