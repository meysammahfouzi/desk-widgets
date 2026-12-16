import SwiftUI

/// The Timer page: a countdown ring on the left, preset or control buttons on the right.
struct TimerFace: View {
    @EnvironmentObject var timer: TimerState

    var body: some View {
        // Redraws twice a second while a timer is active (for the countdown and the blinking
        // "done" state) and rarely when idle.
        let active = timer.status == .running || timer.status == .finished
        TimelineView(.periodic(from: .now, by: active ? 0.5 : 60)) { context in
            HStack(spacing: 14) {
                TimerRing(
                    status: timer.status,
                    remaining: timer.remaining(at: context.date),
                    total: timer.total,
                    blinkOn: Int(context.date.timeIntervalSinceReferenceDate * 2) % 2 == 0
                )
                TimerControls()
            }
        }
    }
}

/// The countdown ring: full when the timer starts, draining as time passes.
struct TimerRing: View {
    let status: TimerState.Status
    let remaining: TimeInterval
    let total: TimeInterval
    let blinkOn: Bool
    /// Replaces the word under the time.
    var title: String? = nil
    /// A small line over the time.
    var caption: String? = nil

    @Environment(\.widgetScale) private var widgetScale

    private var fraction: Double {
        switch status {
        case .idle:     return 0
        case .finished: return blinkOn ? 1 : 0
        default:        return total > 0 ? min(1, remaining / total) : 0
        }
    }

    private var tone: LoadTone {
        switch status {
        case .finished: return .hot
        case .idle:     return .normal
        default:        return fraction <= 0.15 ? .warm : .normal
        }
    }

    private var centerText: String { ClockFormat.countdown(remaining) }

    private var label: String {
        if let title { return title }
        switch status {
        case .idle, .running: return "TIMER"
        case .paused:         return "PAUSED"
        case .finished:       return "DONE"
        }
    }

    var body: some View {
        ZStack {
            GaugeWell()
            SegmentRing(fraction: fraction, tone: tone)

            Text(status == .finished ? "0:00" : centerText)
                .font(.system(size: centerText.count > 5 ? 24 : 30, weight: .bold))
                .monospacedDigit()
                .foregroundColor(Color(hex: 0xE8F1FB))
                .opacity(status == .idle ? 0.45 : 1)

            if let caption {
                Text(caption)
                    .font(.system(size: legibleSize(12, scale: widgetScale, cap: 20), weight: .semibold))
                    .foregroundColor(Color(hex: 0xC3D2E0))
                    .offset(y: -26)
            }

            Text(label)
                .font(.system(size: legibleSize(13, scale: widgetScale, cap: 26), weight: .semibold))
                .tracking(1.2)
                .foregroundColor(Color(hex: 0xC3D2E0))
                .offset(y: 54)
        }
        .frame(width: 148, height: 148)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([title ?? "Timer", caption, centerText].compactMap { $0 }.joined(separator: " "))
    }
}

/// 26 glossy segments on a 270 degree arc, the first `fraction` of them lit.
struct SegmentRing: View {
    let fraction: Double
    var tone: LoadTone = .normal
    /// Turns the last lit segment off, for a blink.
    var blinkingOut = false

    private let segmentCount = 26
    private let sweep = 270.0
    private let wellSize: CGFloat = 148
    private let segmentWidth: CGFloat = 7
    private let segmentLength: CGFloat = 17
    private let outerRadius: CGFloat = 62

    /// Any time left keeps at least one segment lit.
    private var litCount: Int {
        Int((min(1, max(0, fraction)) * Double(segmentCount)).rounded(.up))
    }

    var body: some View {
        ZStack {
            ForEach(0..<segmentCount, id: \.self) { index in
                SegmentPill(on: index < litCount && !(blinkingOut && index == litCount - 1), tone: tone)
                    .frame(width: segmentWidth, height: segmentLength)
                    .offset(y: -(outerRadius - segmentLength / 2))
                    .frame(width: wellSize, height: wellSize)
                    .rotationEffect(.degrees(
                        -sweep / 2 + Double(index) * sweep / Double(segmentCount - 1)
                    ))
                    .animation(.easeOut(duration: 0.25), value: litCount)
            }
        }
        .frame(width: wellSize, height: wellSize)
    }
}

/// Sizes of the Timer's buttons. Three rows, centred, leaving the top corner free
/// for the widget's close and add buttons.
enum TimerControlsLayout {
    static let buttonHeight: CGFloat = 32
    static let spacing: CGFloat = 6
    static let height: CGFloat = 148
    /// Grows on a small widget so it stays about 9 pt on screen, as far as the button's height allows.
    static func fontSize(scale: CGFloat) -> CGFloat {
        legibleSize(14, scale: scale, cap: 24)
    }
    /// Distance from the top of the widget to the first row (14 pt is the widget's padding).
    static let buttonsTop = 14 + (height - 3 * buttonHeight - 2 * spacing) / 2
}

/// Right-hand side of the Timer page: preset lengths while idle, controls once a timer exists.
struct TimerControls: View {
    @EnvironmentObject var timer: TimerState

    /// Minutes, laid out in rows of two.
    private let presets = [[5, 10], [15, 25], [30, 60]]

    var body: some View {
        VStack(spacing: TimerControlsLayout.spacing) {
            switch timer.status {
            case .idle:
                ForEach(presets, id: \.self) { row in
                    HStack(spacing: TimerControlsLayout.spacing) {
                        ForEach(row, id: \.self) { minutes in
                            TimerButton(title: "\(minutes) min") { timer.start(minutes: minutes) }
                        }
                    }
                }
            case .running:
                TimerButton(title: "Pause", prominent: true) { timer.pause() }
                TimerButton(title: "+1 min") { timer.addMinute() }
                TimerButton(title: "Cancel") { timer.cancel() }
            case .paused:
                TimerButton(title: "Resume", prominent: true) { timer.resume() }
                TimerButton(title: "+1 min") { timer.addMinute() }
                TimerButton(title: "Cancel") { timer.cancel() }
            case .finished:
                TimerButton(title: "Again", prominent: true) { timer.restart() }
                TimerButton(title: "Dismiss") { timer.cancel() }
            }
        }
        .frame(width: 148, height: TimerControlsLayout.height)
    }
}

/// A rounded button in the widget's style.
struct TimerButton: View {
    let title: String
    var prominent = false
    let action: () -> Void

    @EnvironmentObject var settings: AppSettings
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetScale) private var widgetScale

    private var ink: Ink { .current(glass: settings.glass, scheme: scheme) }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: TimerControlsLayout.fontSize(scale: widgetScale), weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)   // "10 min" in a half-width button
                .foregroundColor(prominent ? Color(hex: 0x10202F) : ink.strong)
                .frame(maxWidth: .infinity)
                .frame(height: TimerControlsLayout.buttonHeight)
        }
        .buttonStyle(TimerButtonStyle(prominent: prominent, ink: ink))
    }
}

struct TimerButtonStyle: ButtonStyle {
    let prominent: Bool
    let ink: Ink

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return configuration.label
            .background(shape.fill(
                prominent ? Color(hex: LoadTone.normal.colors.mid) : ink.strong.opacity(0.10)
            ))
            .overlay(shape.stroke(ink.strong.opacity(prominent ? 0 : 0.18), lineWidth: 1))
            .contentShape(shape)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}
