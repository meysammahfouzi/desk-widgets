import SwiftUI

/// Sizes and places for the small form of each widget, in widget points at 100%.
/// Rects use a top-left origin, as SwiftUI does.
enum CompactLayout {
    /// `barWidth` is the Timer's bar width while it is docked to the Clock.
    /// `dial` picks the Clock's second small form, the analog face alone.
    static func size(for module: Module, barWidth: CGFloat? = nil, dial: Bool = false) -> CGSize {
        switch module {
        case .clock: return dial ? CGSize(width: 120, height: 120) : CGSize(width: 188, height: 64)
        case .timer: return CGSize(width: barWidth ?? 338, height: 32)
        case .ip:    return CGSize(width: 96, height: 96)
        }
    }

    /// Half the height makes a capsule (the Timer's bar) or a circle (the IP flag).
    static func cornerRadius(for module: Module, dial: Bool = false) -> CGFloat {
        switch module {
        case .clock: return dial ? 60 : 20
        case .timer: return 16
        case .ip:    return 48
        }
    }

    /// Where the hover buttons go at a given size: first "expand", then "close".
    /// They grow on a small widget, like the full widget's corner buttons.
    static func buttonFrames(for module: Module, scale: CGFloat, barWidth: CGFloat? = nil,
                             dial: Bool = false) -> [CGRect] {
        let end = size(for: .timer, barWidth: barWidth).width
        let d = HoverControlLayout.diameter(scale: scale)
        let centers: [CGPoint]
        switch module {
        case .clock: centers = dial
            ? [CGPoint(x: 44, y: 92), CGPoint(x: 76, y: 92)]                  // a row under the hands
            : [CGPoint(x: 166, y: 47), CGPoint(x: 166, y: 17)]                // a column on the right
        case .timer: centers = [CGPoint(x: end - 48, y: 16), CGPoint(x: end - 18, y: 16)]   // at the right end
        case .ip:    centers = [CGPoint(x: 32, y: 71), CGPoint(x: 64, y: 71)]     // a row under the flag
        }
        return centers.map { CGRect(x: $0.x - d / 2, y: $0.y - d / 2, width: d, height: d) }
    }

    /// The third button a finished Timer's bar gets, left of the other two, to stop the chime.
    static func stopButtonFrame(scale: CGFloat, barWidth: CGFloat? = nil) -> CGRect {
        let others = buttonFrames(for: .timer, scale: scale, barWidth: barWidth)
        return others[0].offsetBy(dx: others[0].minX - others[1].minX, dy: 0)
    }
}

/// How full the Timer's bar is: it fills from left to right as the time passes.
enum TimerBar {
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
