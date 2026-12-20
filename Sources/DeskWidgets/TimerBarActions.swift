import SwiftUI

/// The buttons under the Timer's bar while the mouse is over it, top to bottom.
enum TimerBarAction: Hashable {
    /// Start a countdown of that many minutes.
    case start(Int)
    case addMinute, pause, resume, cancel, restart, dismiss

    static func actions(for status: TimerState.Status) -> [TimerBarAction] {
        switch status {
        case .idle:     return [.start(5), .start(10), .start(15)]
        case .running:  return [.cancel, .pause, .addMinute]
        case .paused:   return [.cancel, .resume]
        case .finished: return [.dismiss, .restart]
        }
    }

    @MainActor
    func perform(on timer: TimerState) {
        switch self {
        case .start(let minutes): timer.start(minutes: minutes)
        case .addMinute:        timer.addMinute()
        case .pause:            timer.pause()
        case .resume:           timer.resume()
        case .cancel, .dismiss: timer.cancel()
        case .restart:          timer.restart()
        }
    }

    @MainActor
    func title(for timer: TimerState) -> String {
        switch self {
        case .start(let minutes): return "Start \(minutes) Min"
        case .addMinute: return "+1 Min"
        case .pause:     return "Pause"
        case .resume:    return "Resume"
        case .cancel:    return "Stop"
        case .restart:   return "Restart"
        case .dismiss:   return "Dismiss"
        }
    }
}

/// Where everything goes while the mouse is over the small Timer: the bar, the time left beside it
/// and the buttons under it. Rects are in widget points with a top-left origin.
struct BarHoverLayout: Equatable {
    let status: TimerState.Status
    /// The scale the window is drawn at.
    let scale: CGFloat
    /// The buttons are over the bar, for a bar at the bottom of the screen.
    let above: Bool
    /// The time is right of the bar, for a bar at the left edge of the screen.
    let timeOnRight: Bool

    let size: CGSize
    let bar: CGRect
    /// nil while idle: there is nothing to count down.
    let time: CGRect?
    let buttons: [CGRect]
    let fontSize: CGFloat
    static let gap: CGFloat = 4
    static let spacing: CGFloat = 3

    /// Everything that is drawn.
    var parts: [CGRect] { [bar] + (time.map { [$0] } ?? []) + buttons }

    /// How far a wing reaches in behind its widget, and how far in it is cut off: to the middle of a round
    /// badge, so it looks attached to the ring; the edge of a rectangular widget. It reaches in by a further
    /// half its height, so the rounded end of its pill is hidden.
    var wingTuck: CGFloat = 60
    var wingCut: CGFloat = 60
    /// Lines of text in the wing.
    var wingLines = 1
    /// Set for a Days until or Clock wing, whose `time` rect is the wing.
    var isWing = false

    /// A widget with a wing that slides out of it, to the left (or the right): the Days until event name,
    /// or the small Clock's date (two lines, split by "\n"). The wing's rect runs in behind the widget, which
    /// keeps its place. `round` is for a circle (a badge or the dial); `fillHeight` makes the wing as tall
    /// as the widget (as the ring, for a circle).
    init(wingFor badge: CGSize, label: String, scale: CGFloat, onRight: Bool, round: Bool = true,
         fillHeight: Bool = false) {
        wingCut = round ? 60 : 0
        status = .idle
        self.scale = scale
        above = false
        timeOnRight = onRight
        let lines = label.components(separatedBy: "\n")
        wingLines = lines.count
        isWing = true
        let tall = round ? badge.height - 2 * CompactLayout.badgeMargin : badge.height
        // Text stops growing with a small widget once its lines would no longer fit the wing.
        let font = min(44, max(14, 11 / scale), fillHeight ? tall / (CGFloat(lines.count) * 1.4 + 0.6) : 44)
        fontSize = font
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: font, weight: .semibold)]
        let widest = lines.map { ($0 as NSString).size(withAttributes: attributes).width }.max() ?? 0
        let visible = min(560, (widest + 36).rounded(.up))
        let height = fillHeight ? tall : min(badge.height, (font * 1.7 + 14).rounded())
        // The wing runs in past the cut by its own end's curve, so that curve is hidden and only the straight
        // edges go under the widget.
        wingTuck = wingCut + (height / 2).rounded(.up)
        size = CGSize(width: badge.width + visible, height: badge.height)
        bar = CGRect(x: onRight ? 0 : visible, y: 0, width: badge.width, height: badge.height)
        time = CGRect(x: onRight ? badge.width - wingTuck : 0, y: ((badge.height - height) / 2).rounded(),
                      width: visible + wingTuck, height: height)
        buttons = []
    }

    /// `round` is for the circle form, `barWidth` then being its diameter: no time beside it,
    /// and buttons centred under it unless that would leave the screen (`timeOnRight` at the left edge).
    init(status: TimerState.Status, scale: CGFloat, barWidth: CGFloat, above: Bool, timeOnRight: Bool,
         round: Bool = false, atRightEdge: Bool = false) {
        self.status = status
        self.scale = scale
        self.above = above
        self.timeOnRight = timeOnRight
        // Text and buttons stop shrinking with the widget, so they stay readable on a small one.
        let font = min(44, max(14, 11 / scale))
        let row = min(64, max(26, 18 / scale))
        let barHeight = CompactLayout.size(for: .timer, round: round).height
        let count = TimerBarAction.actions(for: status).count
        let stack = CGFloat(count) * row + CGFloat(count - 1) * Self.spacing
        let timeWidth: CGFloat = status == .idle || round ? 0 : (min(font, 28) * 4.2).rounded(.up)
        let side = timeWidth > 0 ? timeWidth + Self.gap : 0
        // The circle is narrower than its buttons' text needs.
        let buttonWidth = round ? max(barWidth, (font * 6.5).rounded()) : barWidth
        let overhang = buttonWidth - barWidth
        let barX = round ? (timeOnRight ? 0 : atRightEdge ? overhang : overhang / 2) : timeOnRight ? 0 : side
        let barY = above ? stack + Self.gap : 0
        let buttonsY = above ? 0 : barHeight + Self.gap

        fontSize = font
        size = CGSize(width: buttonWidth + side, height: barHeight + Self.gap + stack)
        bar = CGRect(x: barX, y: barY, width: barWidth, height: barHeight)
        time = timeWidth > 0
            ? CGRect(x: timeOnRight ? barWidth + Self.gap : 0, y: barY, width: timeWidth, height: barHeight)
            : nil
        buttons = (0..<count).map {
            CGRect(x: round ? 0 : barX, y: buttonsY + CGFloat($0) * (row + Self.spacing), width: buttonWidth, height: row)
        }
    }
}

/// The time left and the text buttons around the bar.
struct TimerHoverExtras: View {
    let layout: BarHoverLayout

    @EnvironmentObject private var timer: TimerState
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var scheme

    private var ink: Ink { .current(glass: settings.glass, scheme: scheme) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.frame(width: layout.size.width, height: layout.size.height)
            if let rect = layout.time {
                TimelineView(.periodic(from: .now, by: 0.5)) { context in
                    Text(ClockFormat.countdown(timer.remaining(at: context.date)))
                        .font(.system(size: min(layout.fontSize, 28), weight: .bold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundColor(ink.strong)
                }
                .placed(in: rect)
                .reveal(true, from: CGSize(width: layout.timeOnRight ? -12 : 12, height: 0))
            }
            ForEach(Array(zip(TimerBarAction.actions(for: layout.status), layout.buttons).enumerated()), id: \.element.0) { index, item in
                let (action, rect) = item
                Button { action.perform(on: timer) } label: {
                    Text(action.title(for: timer))
                        .font(.system(size: layout.fontSize, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundColor(ink.strong)
                        .padding(.horizontal, 4)
                        .frame(width: rect.width, height: rect.height)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .placed(in: rect)
                // Out from the bar, the nearest first.
                .reveal(true, order: layout.above ? layout.buttons.count - 1 - index : index,
                        from: CGSize(width: 0, height: layout.above ? 14 : -14))
            }
        }
    }
}

private extension View {
    /// Puts the view on its own panel at a rect of the layout.
    func placed(in rect: CGRect) -> some View {
        frame(width: rect.width, height: rect.height)
            .background(PanelBackground(cornerRadius: min(12, rect.height / 2)))
            .offset(x: rect.minX, y: rect.minY)
    }
}
