import SwiftUI

/// Today's date, in a panel by the small Clock while the pointer is on it.
struct ClockDatePanel: View {
    let layout: BarHoverLayout

    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var scheme

    private var ink: Ink { .current(glass: settings.glass, scheme: scheme) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.frame(width: layout.size.width, height: layout.size.height)
            if let rect = layout.date {
                TimelineView(.periodic(from: .now, by: 20)) { context in
                    VStack(spacing: 0) {
                        Text(ClockFormat.fullWeekday(context.date))
                            .font(.system(size: layout.fontSize * 0.8, weight: .semibold))
                            .foregroundColor(ink.strong.opacity(0.7))
                        Text(ClockFormat.fullDay(context.date))
                            .font(.system(size: layout.fontSize, weight: .bold))
                            .foregroundColor(ink.strong)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 6)
                }
                .frame(width: rect.width, height: rect.height)
                .background(PanelBackground(cornerRadius: 14))
                // Out from the clock, with the same spring as the Timer's buttons.
                .reveal(true, from: CGSize(width: 0, height: layout.above ? 14 : -14))
                .offset(x: rect.minX, y: rect.minY)
            }
        }
    }
}
