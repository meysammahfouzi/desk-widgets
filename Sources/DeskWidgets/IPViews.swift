import SwiftUI

/// The IP page: the flag of the public IP's country in a round well on the left, the address
/// and the WebRTC leak status on the right. A leak turns the well red and adds a warning badge.
struct IPFace: View {
    @EnvironmentObject var ip: IPState
    @EnvironmentObject var settings: AppSettings
    @Environment(\.colorScheme) private var scheme

    private var ink: Ink { .current(glass: settings.glass, scheme: scheme) }
    private var leaking: Bool { if case .leaking = ip.leak { return true } else { return false } }

    var body: some View {
        HStack(spacing: 14) {
            flagWell
            details.frame(width: 148, height: 148, alignment: .center)
        }
    }

    private var flagWell: some View {
        ZStack {
            GaugeWell()
            Circle()
                .stroke(Color(hex: LoadTone.hot.colors.mid), lineWidth: 5)
                .opacity(leaking ? 1 : 0)
            Text(flag)
                .font(.system(size: 72))
                .opacity(isOk ? 1 : 0.45)
        }
        .overlay(alignment: .bottomTrailing) {
            if leaking {
                Text("⚠️")
                    .font(.system(size: 30))
                    .padding(6)
                    .background(Circle().fill(Color(hex: LoadTone.hot.colors.bottom)))
                    .offset(x: -2, y: -2)
            }
        }
        .frame(width: 148, height: 148)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var details: some View {
        VStack(alignment: .center, spacing: 4) {
            Text(headline)
                .font(.system(size: 26, weight: .bold, design: .monospaced))
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .foregroundColor(ink.strong)
            Text(subline)
                .font(.system(size: 17, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundColor(ink.soft)
            Text(leakText)
                .font(.system(size: 14, weight: .bold))
                .tracking(0.8)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
                .foregroundColor(leakColor)
                .padding(.top, 6)
        }
    }

    private var isOk: Bool { if case .ok = ip.lookup { return true } else { return false } }

    private var flag: String {
        switch ip.lookup {
        case .ok(_, let code, _): return Flag.emoji(code)
        default: return "🌐"
        }
    }

    private var headline: String {
        switch ip.lookup {
        case .ok(let address, _, _): return address
        case .loading: return "…"
        case .offline: return "Offline"
        case .failed: return "No answer"
        }
    }

    private var subline: String {
        switch ip.lookup {
        case .ok(_, let code, let country):
            return country.isEmpty ? code : "\(country) · \(code)"
        case .loading: return "Looking up"
        case .offline: return "No network"
        case .failed: return "Lookup failed"
        }
    }

    private var leakText: String {
        guard isOk else { return "" }
        switch ip.leak {
        case .leaking: return "WEBRTC LEAK"
        case .none: return "No WebRTC leak"
        case .unknown: return "WebRTC unchecked"
        }
    }

    private var leakColor: Color {
        switch ip.leak {
        case .leaking: return Color(hex: LoadTone.hot.colors.mid)
        case .none: return Color(hex: 0x6FCF8E)
        case .unknown: return ink.faint
        }
    }

    private var accessibilityText: String {
        "\(headline), \(subline). \(leakText)"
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
