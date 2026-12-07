import SwiftUI

/// The Remote page: CPU and RAM rings of one machine reached over SSH.
struct RemoteFace: View {
    @EnvironmentObject var sampler: RemoteSampler
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        HStack(spacing: 14) {
            RemoteRing(label: "CPU", value: sampler.cpu, state: sampler.state, host: settings.remoteHost)
            RemoteRing(label: "RAM", value: sampler.ram, state: sampler.state, host: settings.remoteHost)
        }
    }
}

/// One round gauge. Shows a status instead of numbers whenever there is no fresh reading.
struct RemoteRing: View {
    let label: String
    let value: Double
    let state: RemoteSampler.State
    let host: String?

    @Environment(\.widgetScale) private var widgetScale

    private var live: Bool { state == .live }

    private var statusText: String {
        switch state {
        case .noHost:      return "NO HOST"
        case .connecting:  return "CONNECTING"
        case .live:        return ""
        case .unreachable: return "OFFLINE"
        case .authFailed:  return "AUTH FAILED"
        case .timedOut:    return "TIMED OUT"
        }
    }

    private var tone: LoadTone {
        switch state {
        case .live: return LoadTone(value: value)
        case .connecting, .noHost: return .normal
        default: return .hot
        }
    }

    private var percent: Int { Int((min(1, max(0, value)) * 100).rounded()) }

    var body: some View {
        ZStack {
            GaugeWell()
            SegmentRing(fraction: live ? value : 0, tone: tone)

            if live {
                Text("\(percent)")
                    .font(.system(size: 30, weight: .bold))
                    .monospacedDigit()
                    .foregroundColor(Color(hex: 0xE8F1FB))
            } else {
                Text(statusText)
                    .font(.system(size: 13, weight: .bold))
                    .tracking(0.8)
                    .multilineTextAlignment(.center)
                    .foregroundColor(Color(hex: 0xE8F1FB).opacity(0.7))
                    .frame(width: 70)
            }

            Text(host.map { "\(label) · \($0)" } ?? label)
                .font(.system(size: legibleSize(13, scale: widgetScale, cap: 26), weight: .semibold))
                .tracking(1.2)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundColor(Color(hex: 0xC3D2E0))
                .frame(width: 100)
                .offset(y: 54)
        }
        .frame(width: 148, height: 148)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(live ? "\(label) \(percent) percent" : "\(label) \(statusText)")
    }
}
