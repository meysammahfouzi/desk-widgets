import SwiftUI

/// The clock page: a round analog clock on the left, the weekday and date on the right.
struct ClockFace: View {
    @EnvironmentObject var settings: AppSettings
    @Environment(\.colorScheme) private var scheme

    private var ink: Ink { .current(glass: settings.glass, scheme: scheme) }

    var body: some View {
        // Redraws once a second, which is all a ticking second hand needs.
        TimelineView(.periodic(from: .now, by: 1)) { context in
            HStack(spacing: 14) {
                AnalogClock(date: context.date)
                dateColumn(context.date)
            }
        }
    }

    private func dateColumn(_ date: Date) -> some View {
        VStack(alignment: .center, spacing: 4) {
            Text(ClockFormat.weekday(date))
                .font(.system(size: 42, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundColor(ink.strong)
            Text(ClockFormat.dayMonth(date))
                .font(.system(size: 28, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundColor(ink.soft)
        }
        .frame(width: 148, height: 148, alignment: .center)
    }
}

/// Round clock in the same style as the gauges: a dark well, glossy hour marks and three hands.
struct AnalogClock: View {
    let date: Date

    private let wellSize: CGFloat = 148

    private var parts: (hour: Double, minute: Double, second: Double) {
        let c = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
        let second = Double(c.second ?? 0)
        let minute = Double(c.minute ?? 0) + second / 60
        let hour = Double((c.hour ?? 0) % 12) + minute / 60
        return (hour, minute, second)
    }

    var body: some View {
        let p = parts
        ZStack {
            GaugeWell()

            ForEach(0..<12, id: \.self) { index in
                SegmentPill(on: true, tone: .normal)
                    .frame(width: 6, height: 13)
                    .offset(y: -(62 - 13 / 2))
                    .frame(width: wellSize, height: wellSize)
                    .rotationEffect(.degrees(Double(index) * 30))
            }

            hand(length: 30, width: 5, color: Color(hex: 0xE8F1FB), angle: p.hour * 30)
            hand(length: 44, width: 3.5, color: Color(hex: 0xC3D2E0), angle: p.minute * 6)
            hand(length: 50, width: 1.6, color: Color(hex: LoadTone.warm.colors.mid), angle: p.second * 6)

            Circle()
                .fill(Color(hex: LoadTone.warm.colors.mid))
                .frame(width: 8, height: 8)
        }
        .frame(width: wellSize, height: wellSize)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ClockFormat.time(date, in: .current))
    }

    /// A hand drawn pointing up from the center and then turned to its angle.
    private func hand(length: CGFloat, width: CGFloat, color: Color, angle: Double) -> some View {
        Capsule()
            .fill(color)
            .frame(width: width, height: length)
            .offset(y: -length / 2)
            .frame(width: wellSize, height: wellSize)
            .rotationEffect(.degrees(angle))
    }
}

/// The clock page's drop-down: the time in a few other places, with the offset from here.
struct ZonesPanel: View {
    /// Shown in this order. (Choosing your own is a later step.)
    private let identifiers = ["Asia/Tehran", "UTC", "America/New_York"]

    var body: some View {
        TimelineView(.periodic(from: .now, by: 20)) { context in
            ListPanel(title: "TIME ZONES", rows: rows(at: context.date))
        }
    }

    private func rows(at date: Date) -> [PanelRow] {
        identifiers.compactMap { id -> PanelRow? in
            guard let zone = TimeZone(identifier: id) else { return nil }
            let diff = zone.secondsFromGMT(for: date) - TimeZone.current.secondsFromGMT(for: date)
            return PanelRow(
                id: id,
                name: ClockFormat.city(zone),
                value: "\(ClockFormat.time(date, in: zone))  \(ClockFormat.offset(diff))"
            )
        }
    }
}

/// Small helpers for showing times, dates and city names.
enum ClockFormat {
    static func time(_ date: Date, in zone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.timeZone = zone
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    /// "Mon"
    static func weekday(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.dateFormat = "EEE"
        return formatter.string(from: date)
    }

    /// "Monday"
    static func fullWeekday(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.dateFormat = "EEEE"
        return formatter.string(from: date)
    }

    /// "14 December"
    static func fullDay(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.dateFormat = "d MMMM"
        return formatter.string(from: date)
    }

    /// "7 Dec"
    static func dayMonth(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.dateFormat = "d MMM"
        return formatter.string(from: date)
    }

    /// Time left on a timer: "2:03", or "1:00:00" from an hour up.
    static func countdown(_ remaining: TimeInterval) -> String {
        let seconds = Int(remaining.rounded(.up))
        let h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    /// "Europe/Berlin" becomes "Berlin"; "UTC" stays "UTC".
    static func city(_ zone: TimeZone) -> String {
        let last = zone.identifier.split(separator: "/").last.map(String.init) ?? zone.identifier
        return last.replacingOccurrences(of: "_", with: " ")
    }

    /// Offset from the local time zone: "+2:30", "-6:00" or "same".
    static func offset(_ seconds: Int) -> String {
        guard seconds != 0 else { return "same" }
        let sign = seconds > 0 ? "+" : "-"
        let total = abs(seconds) / 60
        return String(format: "%@%d:%02d", sign, total / 60, total % 60)
    }
}
