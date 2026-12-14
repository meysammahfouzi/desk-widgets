import Foundation
import Network
import Combine

/// What the widget knows about the public IP.
enum IPLookup: Equatable {
    case loading
    case offline
    case failed
    /// `code` is the ISO country code ("" when only the address is known).
    case ok(ip: String, code: String, country: String)
}

/// Looks up the public IP and its country over HTTPS, and checks for a WebRTC leak over UDP.
/// While running, it refreshes at the start, every few minutes and whenever the network changes.
/// Nothing is stored; see the README for the services contacted.
@MainActor
final class IPState: ObservableObject {
    @Published private(set) var lookup: IPLookup = .loading
    @Published private(set) var leak: LeakStatus = .unknown
    /// The address STUN saw us on (shown next to the public IP), if it answered.
    @Published private(set) var webrtcIP: String?

    /// True while a refresh the user asked for is under way.
    @Published private(set) var isRefreshing = false
    /// The made-up address is showing, so nothing may be looked up.
    private var isDemo = false

    /// True between `start()` and `stop()`, that is while the IP widget is open.
    private(set) var isRunning = false

    private var monitor: NWPathMonitor?
    private var refreshTask: Task<Void, Never>?
    private var debounce: Task<Void, Never>?
    private var timer: Timer?
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }()

    /// Begins looking up the address and watching the network. Does nothing if already running.
    func start() {
        guard !isRunning else { return }
        isRunning = true
        // Screenshot aid: DESKWIDGETS_DEMO_IP="203.0.113.42,DE,Germany" shows a made-up address
        // and country and makes no network calls, so a real address never ends up in a picture.
        if let demo = ProcessInfo.processInfo.environment["DESKWIDGETS_DEMO_IP"] {
            let parts = demo.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
            if parts.count == 3 {
                isDemo = true
                lookup = .ok(ip: parts[0], code: parts[1], country: parts[2])
                leak = LeakStatus.none
                webrtcIP = parts[0]
                return
            }
        }
        // A cancelled monitor can't be started again, so each start gets a new one.
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self, weak monitor] path in
            let online = path.status == .satisfied
            Task { @MainActor in
                // An update that was already on its way when we stopped is ignored.
                guard let self, let monitor, self.monitor === monitor else { return }
                self.pathChanged(online: online)
            }
        }
        monitor.start(queue: DispatchQueue(label: "ip.path"))
        self.monitor = monitor
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    /// Stops all network use and forgets what was found.
    func stop() {
        guard isRunning else { return }
        isRunning = false
        isDemo = false
        isRefreshing = false
        monitor?.cancel()
        monitor = nil
        timer?.invalidate()
        timer = nil
        debounce?.cancel()
        refreshTask?.cancel()
        lookup = .loading
        leak = .unknown
        webrtcIP = nil
    }

    deinit {
        monitor?.cancel()
        timer?.invalidate()
    }

    private func pathChanged(online: Bool) {
        debounce?.cancel()
        guard online else {
            refreshTask?.cancel()
            isRefreshing = false
            lookup = .offline
            leak = .unknown
            webrtcIP = nil
            return
        }
        // A VPN switching on fires several path updates in a row: wait until they settle.
        debounce = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            self?.refresh()
        }
    }

    /// The widget's refresh button.
    func refreshByUser() {
        guard isRunning, !isDemo else { return }
        isRefreshing = true
        refresh()
    }

    func refresh() {
        guard !isDemo else { return }
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            guard let self else { return }
            async let h4 = self.publicIP(host: "api.ipify.org")
            async let h6 = self.publicIP(host: "api6.ipify.org")
            async let s4 = Stun.probe(family: .v4)
            async let s6 = Stun.probe(family: .v6)
            let (https4, https6, rawStun4, stun6) = await (h4, h6, s4, s6)
            guard !Task.isCancelled else { return }

            // Debug aid: pretend UDP left from another address, to see the warning.
            let stun4 = ProcessInfo.processInfo.environment["DESKWIDGETS_FAKE_STUN_IP"] ?? rawStun4

            guard let ip = https4 ?? https6 else {
                lookup = lookup == .offline ? .offline : .failed
                leak = .unknown
                webrtcIP = nil
                isRefreshing = false
                return
            }
            leak = Stun.decide(https4: https4, https6: https6, stun4: stun4, stun6: stun6)
            if case .leaking(let address) = leak { webrtcIP = address } else { webrtcIP = stun4 ?? stun6 }

            let place = await self.country(of: ip)
            guard !Task.isCancelled else { return }
            lookup = .ok(ip: ip, code: place?.code ?? "", country: place?.name ?? "")
            isRefreshing = false
        }
    }

    /// The address a website sees us on, from a service that answers with plain text.
    private func publicIP(host: String) async -> String? {
        guard let url = URL(string: "https://\(host)"),
              let (data, response) = try? await session.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              IPv4Address(text) != nil || IPv6Address(text) != nil else { return nil }
        return text
    }

    private func country(of ip: String) async -> (code: String, name: String)? {
        struct Reply: Decodable {
            let success: Bool?
            let country: String?
            let country_code: String?
        }
        guard let url = URL(string: "https://ipwho.is/\(ip)"),
              let (data, _) = try? await session.data(from: url),
              let reply = try? JSONDecoder().decode(Reply.self, from: data),
              reply.success != false,
              let code = reply.country_code, code.count == 2 else { return nil }
        return (code.uppercased(), reply.country ?? code)
    }
}

enum Flag {
    /// "DE" becomes the German flag: two regional-indicator symbols. Anything else gets a globe.
    static func emoji(_ code: String) -> String {
        let letters = code.uppercased().unicodeScalars
        guard letters.count == 2, letters.allSatisfy({ $0.value >= 65 && $0.value <= 90 }) else { return "🌐" }
        return String(String.UnicodeScalarView(letters.compactMap { Unicode.Scalar(0x1F1E6 + $0.value - 65) }))
    }
}
