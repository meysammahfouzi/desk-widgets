import SwiftUI
import AppKit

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

    /// The country's flag cut out of its emoji, or nil while there is no country to show.
    private var flagImage: NSImage? {
        guard case .ok(_, let code, _) = ip.lookup else { return nil }
        return FlagImage.of(code)
    }

    var body: some View {
        ZStack {
            // Just inside the rim, so no dark edge shows around it. It backs a flag that
            // doesn't cover the circle (Nepal's), and the globe.
            GaugeWell()
                .padding(flagImage == nil ? 0 : 1.5)
            if let flagImage {
                // A little larger than the circle, so the flag's waving edges stay outside it.
                Image(nsImage: flagImage)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: size * 1.16, height: size * 1.16)
                    .frame(width: size, height: size)
                    .clipShape(Circle().inset(by: 0.5))   // no fringe outside the frame
                RaisedFrame(width: max(4, size * 0.04))
            } else {
                Text("🌐")
                    .font(.system(size: size * 0.49))
                    .opacity(isOk ? 1 : 0.45)
            }
            Circle()
                .strokeBorder(Color(hex: LoadTone.hot.colors.mid), lineWidth: 6)
                .opacity(leaking ? 1 : 0)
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
        .opacity(ip.isRefreshing ? 0.45 : 1)
        .animation(.easeInOut(duration: 0.2), value: ip.isRefreshing)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(IPText.summary(lookup: ip.lookup, leak: ip.leak))
    }
}

/// A narrow white rim that stands proud of what it surrounds: lit from above,
/// with a soft shadow falling inside it.
private struct RaisedFrame: View {
    let width: CGFloat

    var body: some View {
        ZStack {
            // The shadow the rim casts on the flag, deeper under the top edge.
            Circle()
                .inset(by: width)
                .stroke(Color.black.opacity(0.55), lineWidth: width)
                .blur(radius: width * 0.6)
                .offset(y: width * 0.35)
                .clipShape(Circle().inset(by: width))
            Circle()
                .strokeBorder(LinearGradient(colors: [.white, Color(hex: 0xD5DCE3), Color(hex: 0x8E99A4)],
                                             startPoint: .top, endPoint: .bottom),
                              lineWidth: width)
            // The crease where the rim meets the flag.
            Circle().inset(by: width - 0.5).stroke(Color.black.opacity(0.3), lineWidth: 1)
        }
    }
}

/// A flag emoji as a picture without the empty space around it, so it can fill a circle.
@MainActor
enum FlagImage {
    private static var cache: [String: NSImage] = [:]

    /// nil when there is no flag for the code.
    static func of(_ code: String) -> NSImage? {
        if let image = cache[code] { return image }
        let emoji = Flag.emoji(code)
        guard emoji != "🌐", let image = draw(emoji) else { return nil }
        cache[code] = image
        return image
    }

    private static func draw(_ emoji: String) -> NSImage? {
        let side = 320
        guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8,
                                      bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        let text = NSAttributedString(string: emoji, attributes: [.font: NSFont.systemFont(ofSize: 240)])
        let size = text.size()
        text.draw(at: NSPoint(x: (CGFloat(side) - size.width) / 2, y: (CGFloat(side) - size.height) / 2))
        NSGraphicsContext.restoreGraphicsState()

        guard let data = context.data else { return nil }
        let pixels = data.bindMemory(to: UInt8.self, capacity: side * side * 4)
        var minX = side, minY = side, maxX = -1, maxY = -1
        for y in 0..<side {
            for x in 0..<side where pixels[(y * side + x) * 4 + 3] > 200 {
                minX = min(minX, x); maxX = max(maxX, x)
                minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard maxX >= minX, let whole = context.makeImage(),
              let cut = whole.cropping(to: CGRect(x: minX, y: minY, width: maxX - minX + 1,
                                                  height: maxY - minY + 1)) else { return nil }
        return NSImage(cgImage: cut, size: NSSize(width: cut.width, height: cut.height))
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
