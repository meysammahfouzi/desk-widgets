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
        .frame(width: WidgetLayout.daysUntil.width - 28, height: WidgetLayout.daysUntil.height - 28)
    }

    @ViewBuilder
    private func content(now: Date) -> some View {
        if let item = DaysUntil.shown(state.items, now: now) {
            let days = DaysUntil.days(from: now, to: item.date)
            let color = days == 0 ? Color(hex: 0x4CD08A) : days < 0 ? ink.soft : ink.strong
            let number = Text(DaysUntil.headline(days: days))
                .font(.system(size: days == 0 ? 46 : abs(days) >= 100 ? 52 : 68, weight: .bold, design: .rounded))
                .lineLimit(1)
                .foregroundColor(color)
            let caption = Text(DaysUntil.caption(days: days))
                .font(.system(size: legibleSize(24, scale: widgetScale, cap: 30), weight: .semibold))
                .lineLimit(1)
                .foregroundColor(ink.soft)
            let name = Text(item.label.isEmpty ? item.date.formatted(date: .abbreviated, time: .omitted) : item.label)
                .font(.system(size: legibleSize(36, scale: widgetScale, cap: 44), weight: .semibold))
                .foregroundColor(ink.strong)
            // The number on the left, the words on the right. A long name wraps and shrinks to fit.
            HStack(spacing: 18) {
                number.fixedSize()
                VStack(alignment: .leading, spacing: 2) {
                    // Only after the date, where a bare number would be ambiguous.
                    if days < 0 { caption.minimumScaleFactor(0.6) }
                    name.lineLimit(2).minimumScaleFactor(0.5)
                }
            }
            .padding(.horizontal, 4)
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

/// The event name in a wing that slides out from behind the small badge while the pointer is on it,
/// as if it were part of the ring.
struct DaysUntilWing: View {
    let layout: BarHoverLayout

    @ObservedObject private var state = DaysUntilState.shared

    var body: some View {
        SlideWing(layout: layout) {
            DaysUntil.wingText(state.items, now: Date(), compact: layout.wingTuck == 60)
        }
    }
}

/// The small Clock's weekday and date in a wing that slides out of it.
struct ClockDateWing: View {
    let layout: BarHoverLayout

    var body: some View {
        SlideWing(layout: layout) {
            let now = Date()
            return ClockFormat.fullWeekday(now) + "\n" + ClockFormat.fullDay(now)
        }
    }
}

/// A one-line pill that slides out from behind a widget, to the side the layout chose.
struct SlideWing: View {
    let layout: BarHoverLayout
    let text: () -> String?

    init(layout: BarHoverLayout, text: @escaping () -> String?) {
        self.layout = layout
        self.text = text
    }

    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var scheme
    @State private var out = false

    private var ink: Ink { .current(glass: settings.glass, scheme: scheme) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.frame(width: layout.size.width, height: layout.size.height)
            if let rect = layout.time, let text = text() {
                let tuck = layout.wingTuck
                Text(text)
                    .font(.system(size: layout.fontSize, weight: .semibold))
                    .foregroundColor(ink.strong)
                    .lineLimit(layout.wingLines)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.6)
                    // The text stays in the part that sticks out; the rest is behind the widget.
                    .padding(.leading, layout.timeOnRight ? tuck + 8 : 14)
                    .padding(.trailing, layout.timeOnRight ? 14 : tuck + 8)
                    .frame(width: rect.width, height: rect.height)
                    .background(PanelBackground(cornerRadius: rect.height / 2))
                    // Starts all the way in, behind the widget (the mask cuts off what would pass its edge).
                    .offset(x: rect.minX + (out ? 0 : (layout.timeOnRight ? -rect.width : rect.width)), y: rect.minY)
                    .onAppear {
                        // On the next turn, once the window has grown, so only the slide is animated.
                        RunLoop.main.perform(inModes: [.common]) {
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.78)) { out = true }
                        }
                    }
            }
        }
        // Nothing of the wing shows on the widget's far side, however far it is pushed in.
        .mask(alignment: .topLeading) {
            Rectangle()
                .frame(width: layout.timeOnRight ? layout.size.width - layout.bar.maxX + layout.wingCut
                                                 : layout.bar.minX + layout.wingCut)
                .offset(x: layout.timeOnRight ? layout.bar.maxX - layout.wingCut : 0)
        }
    }
}
