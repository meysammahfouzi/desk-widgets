import SwiftUI

/// The IP page: the flag of the public IP's country in a round well on the left, the address
/// and the WebRTC leak status on the right. A leak turns the well red and adds a warning badge.
struct IPFace: View {
    @EnvironmentObject var ip: IPState
    @EnvironmentObject var settings: AppSettings
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetScale) private var widgetScale

    private var ink: Ink { .current(glass: settings.glass, scheme: scheme) }

    /// When the widget is small, the flag well shrinks so the text beside it can be bigger and stay readable.
    private var wellSize: CGFloat { widgetScale < 0.6 ? 104 : 148 }

    var body: some View {
        HStack(spacing: 14) {
            IPFlagWell(size: wellSize)
            details.frame(width: 296 - wellSize, height: 148, alignment: .center)
        }
    }

    private var details: some View {
        VStack(alignment: .center, spacing: 4) {
            Text(headline)
                .font(.system(size: legibleSize(22, scale: widgetScale, cap: 26), weight: .bold, design: .monospaced))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .foregroundColor(ink.strong)
            Text(subline)
                .font(.system(size: legibleSize(16, scale: widgetScale, cap: 22), weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundColor(ink.soft)
            Text(leakText)
                .font(.system(size: legibleSize(13, scale: widgetScale, cap: 20), weight: .bold))
                .tracking(0.4)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
                .foregroundColor(leakColor)
                .padding(.top, 6)
        }
    }

    private var headline: String { IPText.headline(ip.lookup) }
    private var subline: String { IPText.subline(ip.lookup) }
    private var leakText: String { IPText.leak(lookup: ip.lookup, leak: ip.leak) }

    private var leakColor: Color {
        // The light glass panel lets the desktop through, so use deeper colors there to stay readable.
        let lightGlass = settings.glass && scheme == .light
        switch ip.leak {
        case .leaking: return Color(hex: lightGlass ? 0xB3190F : LoadTone.hot.colors.mid)
        case .none: return Color(hex: lightGlass ? 0x14702F : 0x6FCF8E)
        case .unknown: return lightGlass ? ink.soft : ink.faint
        }
    }
}

/// The flag in its round well. A leak adds a red ring and a warning badge; no answer dims it.
struct IPFlagWell: View {
    let size: CGFloat
    @EnvironmentObject var ip: IPState

    private var leaking: Bool { if case .leaking = ip.leak { return true } else { return false } }
    private var isOk: Bool { if case .ok = ip.lookup { return true } else { return false } }

    private var flag: String {
        switch ip.lookup {
        case .ok(_, let code, _): return Flag.emoji(code)
        default: return "🌐"
        }
    }

    var body: some View {
        ZStack {
            GaugeWell()
            Circle()
                .stroke(Color(hex: LoadTone.hot.colors.mid), lineWidth: 5)
                .opacity(leaking ? 1 : 0)
            Text(flag)
                .font(.system(size: size * 0.49))
                .opacity(isOk ? 1 : 0.45)
        }
        .overlay(alignment: .bottomTrailing) {
            if leaking {
                Text("⚠️")
                    .font(.system(size: size * 0.2))
                    .padding(size * 0.04)
                    .background(Circle().fill(Color(hex: LoadTone.hot.colors.bottom)))
                    .offset(x: -2, y: -2)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(IPText.summary(lookup: ip.lookup, leak: ip.leak))
    }
}

/// The words for what is known about the address, shared by the full and small widget.
enum IPText {
    static func headline(_ lookup: IPLookup) -> String {
        switch lookup {
        case .ok(let address, _, _): return address
        case .loading: return "…"
        case .offline: return "Offline"
        case .failed: return "No answer"
        }
    }

    static func subline(_ lookup: IPLookup) -> String {
        switch lookup {
        case .ok(_, let code, let country):
            return country.isEmpty ? code : "\(country) · \(code)"
        case .loading: return "Looking up"
        case .offline: return "No network"
        case .failed: return "Lookup failed"
        }
    }

    static func leak(lookup: IPLookup, leak: LeakStatus) -> String {
        guard case .ok = lookup else { return "" }
        switch leak {
        case .leaking: return "WEBRTC LEAK"
        case .none: return "No WebRTC leak"
        case .unknown: return "WebRTC unchecked"
        }
    }

    static func summary(lookup: IPLookup, leak status: LeakStatus) -> String {
        "\(headline(lookup)), \(subline(lookup)). \(leak(lookup: lookup, leak: status))"
    }
}

/// The IP page's drop-down: the address websites see, the address WebRTC (UDP) leaves from, and the verdict.
struct IPPanel: View {
    @EnvironmentObject var ip: IPState

    var body: some View {
        ListPanel(title: "IP AND WEBRTC", rows: rows)
    }

    private var rows: [PanelRow] {
        guard case .ok(let address, _, _) = ip.lookup else { return [] }
        let verdict: String
        switch ip.leak {
        case .leaking: verdict = "LEAK"
        case .none: verdict = "No leak"
        case .unknown: verdict = "Unchecked"
        }
        return [
            PanelRow(id: "web", name: "Public IP", value: address),
            PanelRow(id: "udp", name: "WebRTC IP", value: ip.webrtcIP ?? "no answer"),
            PanelRow(id: "verdict", name: "Status", value: verdict)
        ]
    }
}
