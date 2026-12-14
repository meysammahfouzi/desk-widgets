import SwiftUI

/// The small form of a widget: digital time, a progress bar, or the flag in a circle.
struct CompactView: View {
    let module: Module
    @EnvironmentObject private var window: HoverState

    var body: some View {
        let size = CompactLayout.size(for: module, barWidth: window.barWidth, dial: window.dial)
        Group {
            switch module {
            case .clock:
                if window.dial { DialClock() } else { DigitalClock() }
            case .timer: TimerProgressBar()
            case .ip: IPBadge()
            }
        }
        .frame(width: size.width, height: size.height)
        .background(PanelBackground(cornerRadius: CompactLayout.cornerRadius(for: module, dial: window.dial)))
    }
}

/// The full clock's analog face, filling the small circle.
struct DialClock: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            AnalogClock(date: context.date)
                .scaleEffect(CompactLayout.size(for: .clock, dial: true).width / 148)
        }
    }
}

struct DigitalClock: View {
    @EnvironmentObject var settings: AppSettings
    @Environment(\.colorScheme) private var scheme

    private var ink: Ink { .current(glass: settings.glass, scheme: scheme) }

    var body: some View {
        // Ticks on the half seconds, for the blinking colon.
        TimelineView(.periodic(from: Date(timeIntervalSinceReferenceDate: 0), by: 0.5)) { context in
            let time = ClockFormat.time(context.date, in: .current)
            SegmentTime(text: time, colonLit: SevenSegment.colonLit(at: context.date), color: ink.strong)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Clock \(time)")
        }
    }
}

/// Empty while idle, blue while running (amber near the end or when paused), red and blinking when done.
struct TimerProgressBar: View {
    @EnvironmentObject var timer: TimerState

    var body: some View {
        let active = timer.status == .running || timer.status == .finished
        TimelineView(.periodic(from: .now, by: active ? 0.5 : 60)) { context in
            let fill = TimerBar.fill(status: timer.status,
                                     remaining: timer.remaining(at: context.date), total: timer.total)
            let blinkOn = Int(context.date.timeIntervalSinceReferenceDate * 2) % 2 == 0
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(hex: 0x242424, opacity: 0.75))
                    Capsule()
                        .fill(Color(hex: tone(fill: fill).colors.mid))
                        .frame(width: fill > 0 ? max(geo.size.height, geo.size.width * fill) : 0)
                        .opacity(timer.status == .finished && !blinkOn ? 0.3 : 1)
                }
            }
            .padding(6)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Timer \(Int(fill * 100))% elapsed")
        }
    }

    private func tone(fill: Double) -> LoadTone {
        switch timer.status {
        case .finished: return .hot
        case .paused:   return .warm
        default:        return fill >= 0.85 ? .warm : .normal
        }
    }
}

struct IPBadge: View {
    @EnvironmentObject var ip: IPState

    var body: some View {
        IPFlagWell(size: 96)
            .help(IPText.summary(lookup: ip.lookup, leak: ip.leak))
    }
}
