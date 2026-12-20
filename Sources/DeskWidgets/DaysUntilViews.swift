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
            let color = days == 0 ? Color(hex: 0x4CD08A) : days < 0 ? ink.soft : ink.strong
            let number = Text(DaysUntil.headline(days: days))
                .font(.system(size: days == 0 ? 50 : 68, weight: .bold, design: .rounded))
                .lineLimit(1)
                .foregroundColor(color)
            let caption = Text(DaysUntil.caption(days: days))
                .font(.system(size: legibleSize(24, scale: widgetScale, cap: 30), weight: .semibold))
                .foregroundColor(ink.soft)
            let name = Text(item.label.isEmpty ? item.date.formatted(date: .abbreviated, time: .omitted) : item.label)
                .font(.system(size: legibleSize(22, scale: widgetScale, cap: 28), weight: .medium))
                .lineLimit(1)
                .foregroundColor(ink.faint)
            // Two columns (the number on the left, the words on the right) when they fit side by side;
            // otherwise stacked, where a long name may shrink.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 20) {
                    number.fixedSize()
                    VStack(alignment: .leading, spacing: 2) { caption.fixedSize(); name.fixedSize() }
                }
                VStack(spacing: 2) {
                    number.minimumScaleFactor(0.5)
                    caption
                    name.minimumScaleFactor(0.6)
                }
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
