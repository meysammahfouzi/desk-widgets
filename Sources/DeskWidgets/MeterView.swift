import SwiftUI
import AppKit

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

/// How much the widget is currently scaled (1 = 100%). Lets small text stay readable.
private struct WidgetScaleKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1
}

extension EnvironmentValues {
    var widgetScale: CGFloat {
        get { self[WidgetScaleKey.self] }
        set { self[WidgetScaleKey.self] = newValue }
    }
}

/// Font size that grows as the widget shrinks, so small labels stay about 9 pt on screen.
func legibleSize(_ base: CGFloat, scale: CGFloat, cap: CGFloat) -> CGFloat {
    min(cap, max(base, 9 / max(scale, 0.01)))
}

/// Text and icon colors that stay readable on the panel: light ink on the dark solid panel
/// and on dark glass, dark ink on light glass.
struct Ink {
    let strong: Color   // main text and icons
    let soft: Color     // secondary text
    let faint: Color    // small titles

    static func current(glass: Bool, scheme: ColorScheme) -> Ink {
        if glass && scheme == .light {
            return Ink(strong: Color(hex: 0x16222E), soft: Color(hex: 0x34465A), faint: Color(hex: 0x4E6277))
        }
        return Ink(strong: Color(hex: 0xE8F1FB), soft: Color(hex: 0xC3D2E0), faint: Color(hex: 0xA9BBCD))
    }
}

/// Sizes at 100%. The drop-down panel sits under the widget when it is open.
enum WidgetLayout {
    static let widget = CGSize(width: 338, height: 176)
    static let trayGap: CGFloat = 8
    /// Height of each drop-down panel.
    static let trayHeight: CGFloat = 120
    /// Extra window height needed for a number of drop-down panels (0 when closed).
    static func trayExtra(panels: Int) -> CGFloat {
        panels > 0 ? CGFloat(panels) * (trayGap + trayHeight) : 0
    }
}

/// Scales the whole widget to fit the window and provides the right-click menu.
struct ScaledMeter: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var deck: DeckState

    private var baseSize: CGSize {
        CGSize(
            width: WidgetLayout.widget.width,
            height: WidgetLayout.widget.height + WidgetLayout.trayExtra(panels: deck.panelCount)
        )
    }
    private let sizes: [Double] = [0.3, 0.4, 0.5, 0.75, 1.0, 1.25, 1.5, 2.0]

    var body: some View {
        GeometryReader { geo in
            let scale = max(geo.size.width / baseSize.width, 0.01)
            VStack(spacing: WidgetLayout.trayGap) {
                MeterView()
                    .frame(width: WidgetLayout.widget.width, height: WidgetLayout.widget.height)
                if deck.isOpen {
                    DrawerView()
                }
            }
                .frame(width: baseSize.width, height: baseSize.height, alignment: .top)
                .environment(\.widgetScale, scale)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                .contextMenu {
                    Menu("Size") {
                        ForEach(sizes, id: \.self) { size in
                            // A Toggle shows the native checkmark next to the current size.
                            Toggle("\(Int(size * 100))%", isOn: Binding(
                                get: { abs(Double(scale) - size) < 0.02 },
                                set: { _ in
                                    NSApp.windows.compactMap { $0 as? FloatingPanel }.first?.setScale(CGFloat(size))
                                }
                            ))
                        }
                    }
                    if Module.allCases.count > 1 {
                        Menu("Modules") {
                            ForEach(Module.allCases) { module in
                                Toggle(module.title, isOn: Binding(
                                    get: { deck.enabled.contains(module) },
                                    set: { deck.setEnabled(module, $0) }
                                ))
                            }
                        }
                    }
                    Menu("Remote host") {
                        let aliases = SSHConfig.hostAliases()
                        Toggle("None", isOn: Binding(
                            get: { settings.remoteHost == nil },
                            set: { _ in settings.remoteHost = nil }
                        ))
                        ForEach(aliases, id: \.self) { alias in
                            Toggle(alias, isOn: Binding(
                                get: { settings.remoteHost == alias },
                                set: { _ in settings.remoteHost = alias }
                            ))
                        }
                        if aliases.isEmpty {
                            Text("No hosts in ~/.ssh/config")
                        }
                    }
                    Toggle("Glass background", isOn: $settings.glass)
                    Divider()
                    Button("Quit Desk Widgets") { NSApp.terminate(nil) }
                }
        }
    }
}

/// The widget itself: a rounded panel showing the current page, with the page dots
/// along its bottom edge.
struct MeterView: View {
    @EnvironmentObject var deck: DeckState

    var body: some View {
        Group {
            switch deck.page {
            case .clock: ClockFace()
            case .timer: TimerFace()
            case .remote: RemoteFace()
            }
        }
        .padding(14)
        .background(PanelBackground())
        .overlay(alignment: .bottomLeading) { PageDots() }
        .fixedSize()
    }
}

/// One dot per switched-on module along the bottom-left; click a dot to show that page.
struct PageDots: View {
    @EnvironmentObject var deck: DeckState
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var timer: TimerState
    @Environment(\.colorScheme) private var scheme

    private var ink: Ink { .current(glass: settings.glass, scheme: scheme) }

    /// A dot is amber while its timer is running or finished, so you can see it from another page.
    private func dotColor(_ module: Module) -> Color {
        let selected = module == deck.page
        if module == .timer, timer.status == .running || timer.status == .finished {
            return Color(hex: LoadTone.warm.colors.mid).opacity(selected ? 1 : 0.85)
        }
        return ink.strong.opacity(selected ? 0.85 : 0.30)
    }

    var body: some View {
        if deck.modules.count > 1 {
            HStack(spacing: 0) {
                ForEach(deck.modules) { module in
                    Button {
                        deck.select(module)
                    } label: {
                        Circle()
                            .fill(dotColor(module))
                            .frame(width: 7, height: 7)
                            .padding(5)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(module.title)
                }
            }
            .padding(.leading, 12)
            .padding(.bottom, 4)
        }
    }
}

/// Lit-segment colors: blue normally, amber when time is running low, red when it is done.
enum LoadTone {
    case normal, warm, hot

    /// Blue below 70%, amber from 70%, red from 90%.
    init(value: Double) {
        self = value >= 0.9 ? .hot : (value >= 0.7 ? .warm : .normal)
    }

    var colors: (top: UInt32, mid: UInt32, bottom: UInt32, edge: UInt32) {
        switch self {
        case .normal: return (0xD9EEFF, 0x8CC4F7, 0x5AA2EC, 0x1E4B7D)
        case .warm:   return (0xFFF1CC, 0xFBC24A, 0xE39A12, 0x7A5200)
        case .hot:    return (0xFFD9D6, 0xF77B72, 0xDB3B30, 0x7A1E18)
        }
    }
}

/// The dark recessed circle behind a gauge or the clock face.
struct GaugeWell: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        Circle()
            .fill(RadialGradient(
                colors: settings.glass
                    ? [Color(hex: 0x2C2C2C, opacity: 0.55), Color(hex: 0x141414, opacity: 0.72)]
                    : [Color(hex: 0x323232), Color(hex: 0x242424)],
                center: UnitPoint(x: 0.5, y: 0.35),
                startRadius: 0, endRadius: 110
            ))
            .overlay(
                // soft inner shadow along the top edge
                Circle()
                    .stroke(Color.black.opacity(0.7), lineWidth: 6)
                    .blur(radius: 4)
                    .offset(y: 3)
                    .clipShape(Circle())
            )
            .overlay(
                Circle().stroke(Color.white.opacity(0.08), lineWidth: 1)
            )
    }
}

/// A single glossy pill. The top edge faces outward when rotated onto the ring.
struct SegmentPill: View {
    let on: Bool
    var tone: LoadTone = .normal

    private var gradient: Gradient {
        if on {
            let c = tone.colors
            return Gradient(stops: [
                .init(color: Color(hex: c.top), location: 0),
                .init(color: Color(hex: c.mid), location: 0.45),
                .init(color: Color(hex: c.bottom), location: 1)
            ])
        }
        return Gradient(stops: [
            .init(color: Color(hex: 0x66727D), location: 0),
            .init(color: Color(hex: 0x47515B), location: 1)
        ])
    }

    var body: some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(LinearGradient(gradient: gradient, startPoint: .top, endPoint: .bottom))
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(
                        on ? Color(hex: tone.colors.edge, opacity: 0.55) : Color.black.opacity(0.35),
                        lineWidth: 1
                    )
            )
            .overlay(alignment: .top) {
                Capsule()
                    .fill(Color.white.opacity(on ? 0.6 : 0.18))
                    .frame(height: 1)
                    .padding(.horizontal, 2)
                    .padding(.top, 1)
            }
    }
}

/// The shiny parts of the glass panel: a soft highlight over the top half,
/// a faint diagonal streak of light and a little shade along the bottom.
/// Drawn behind the rings, so it never washes them out.
struct GlassSheen: View {
    private let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    var body: some View {
        ZStack {
            shape.fill(LinearGradient(
                colors: [Color.white.opacity(0.30), Color.white.opacity(0)],
                startPoint: .top,
                endPoint: UnitPoint(x: 0.5, y: 0.55)
            ))
            shape.fill(LinearGradient(
                stops: [
                    .init(color: Color.white.opacity(0), location: 0.30),
                    .init(color: Color.white.opacity(0.14), location: 0.46),
                    .init(color: Color.white.opacity(0), location: 0.62)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ))
            shape.fill(LinearGradient(
                colors: [Color.black.opacity(0), Color.black.opacity(0.10)],
                startPoint: UnitPoint(x: 0.5, y: 0.6),
                endPoint: .bottom
            ))
        }
        .allowsHitTesting(false)
    }
}


/// The rounded panel look (solid or glass) shared by the widget and the drop-down panel.
struct PanelBackground: View {
    @EnvironmentObject var settings: AppSettings
    private let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    var body: some View {
        ZStack {
            shape.fill(LinearGradient(
                colors: settings.glass
                    ? [Color.white.opacity(0.16), Color.white.opacity(0.05)]
                    : [Color(hex: 0x454545), Color(hex: 0x363636)],
                startPoint: .top, endPoint: .bottom
            ))
            if settings.glass {
                GlassSheen()
            }
            shape.stroke(settings.glass ? Color.clear : Color(hex: 0x2A2A2A), lineWidth: 1)
            if settings.glass {
                // Rim light: bright along the top edge, fading toward the bottom.
                shape.strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.80), Color.white.opacity(0.22)],
                        startPoint: .top, endPoint: .bottom
                    ),
                    lineWidth: 1.5
                )
            }
        }
    }
}

/// What is under the widget when the drop-down is open: depends on the current page.
struct DrawerView: View {
    @EnvironmentObject var deck: DeckState

    var body: some View {
        switch deck.page {
        case .clock: ZonesPanel()
        case .timer, .remote: EmptyView()
        }
    }
}

/// One line of a drop-down panel: a name on the left and a value on the right.
struct PanelRow: Identifiable {
    let id: String
    let name: String
    let value: String
}

/// A full-width panel: a title and up to three rows.
struct ListPanel: View {
    let title: String
    let rows: [PanelRow]

    @Environment(\.widgetScale) private var widgetScale
    @EnvironmentObject var settings: AppSettings
    @Environment(\.colorScheme) private var scheme

    private var ink: Ink { .current(glass: settings.glass, scheme: scheme) }
    private var textSize: CGFloat { legibleSize(15, scale: widgetScale, cap: 18) }
    private var titleSize: CGFloat { legibleSize(11.5, scale: widgetScale, cap: 14) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: titleSize, weight: .bold))
                .tracking(1.4)
                .foregroundColor(ink.faint)
            if rows.isEmpty {
                Text("Measuring…")
                    .font(.system(size: textSize))
                    .foregroundColor(ink.faint)
            } else {
                ForEach(rows) { row in
                    HStack(spacing: 8) {
                        Text(row.name)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .truncationMode(.tail)
                        Spacer(minLength: 6)
                        Text(row.value)
                            .monospacedDigit()
                            .foregroundColor(ink.strong)
                    }
                    .font(.system(size: textSize, weight: .semibold))
                    .foregroundColor(ink.strong)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .frame(width: WidgetLayout.widget.width, height: WidgetLayout.trayHeight, alignment: .topLeading)
        .background(PanelBackground())
    }
}
