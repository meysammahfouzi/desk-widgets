import SwiftUI

/// Days until: a big number of days, with the label under it. Redraws each minute, so it flips at midnight.
struct DaysUntilFace: View {
    @ObservedObject private var state = DaysUntilState.shared
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetScale) private var widgetScale

    private var ink: Ink { .current(glass: settings.glass, scheme: scheme) }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            content(now: context.date)
        }
        .frame(width: 310, height: 148)
    }

    @ViewBuilder
    private func content(now: Date) -> some View {
        if let item = DaysUntil.shown(state.items, now: now) {
            let days = DaysUntil.days(from: now, to: item.date)
            VStack(spacing: 2) {
                Text(DaysUntil.headline(days: days))
                    .font(.system(size: days == 0 ? 54 : 78, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .foregroundColor(days == 0 ? Color(hex: 0x4CD08A) : days < 0 ? ink.soft : ink.strong)
                Text(DaysUntil.caption(days: days))
                    .font(.system(size: legibleSize(18, scale: widgetScale, cap: 24), weight: .semibold))
                    .foregroundColor(ink.soft)
                Text(item.label.isEmpty ? item.date.formatted(date: .abbreviated, time: .omitted) : item.label)
                    .font(.system(size: legibleSize(16, scale: widgetScale, cap: 22), weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundColor(ink.faint)
            }
        } else {
            VStack(spacing: 6) {
                Image(systemName: "calendar").font(.system(size: 40)).foregroundColor(ink.soft)
                Text("Right-click to add a date")
                    .font(.system(size: legibleSize(16, scale: widgetScale, cap: 22), weight: .medium))
                    .foregroundColor(ink.soft)
            }
        }
    }
}

/// The small form: the number in a round badge with the same raised rim as the flag.
struct DaysUntilBadge: View {
    @ObservedObject private var state = DaysUntilState.shared

    var body: some View {
        let size = CompactLayout.size(for: .daysUntil).width - 2 * CompactLayout.badgeMargin
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let item = DaysUntil.shown(state.items, now: context.date)
            let days = item.map { DaysUntil.days(from: context.date, to: $0.date) }
            VStack(spacing: 0) {
                Text(days.map { DaysUntil.headline(days: $0) } ?? "–")
                    .font(.system(size: days == 0 ? 24 : 40, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(days.map { DaysUntil.unit(days: $0) } ?? "no date")
                    .font(.system(size: 13, weight: .semibold))
                    .opacity(0.8)
            }
            .foregroundColor(Color(hex: 0xE8F1FB))
            .frame(width: size, height: size)
            .background(Circle().fill(Color(hex: 0x1B2836)))
            .overlay(RaisedFrame(width: max(4, size * 0.04)))
            .help(item.map { "\($0.label.isEmpty ? "" : $0.label + ": ")\($0.date.formatted(date: .long, time: .omitted))" }
                  ?? "Right-click to add a date")
        }
        .badgeShadow()
    }
}
