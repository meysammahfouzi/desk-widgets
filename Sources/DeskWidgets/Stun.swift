import Foundation
import Network

/// Whether a WebRTC (STUN over UDP) leak was found.
enum LeakStatus: Equatable {
    /// Not checked yet, or the STUN server could not be reached (never shown as a warning).
    case unknown
    case none
    /// UDP leaves from this address, which is not the one websites see.
    case leaking(String)
}

enum IPFamily {
    case v4, v6
}

/// A minimal STUN client (RFC 5389): one Binding Request, and the address the server saw us on.
/// Browsers do the same thing for WebRTC, and over UDP it can bypass a VPN tunnel.
enum Stun {
    static let magicCookie: [UInt8] = [0x21, 0x12, 0xA4, 0x42]

    /// A Binding Request with no attributes: 20-byte header only.
    static func bindingRequest(transactionID: [UInt8]) -> Data {
        precondition(transactionID.count == 12)
        return Data([0x00, 0x01, 0x00, 0x00] + magicCookie + transactionID)
    }

    /// The address from a Binding Success Response (XOR-MAPPED-ADDRESS, or the older
    /// MAPPED-ADDRESS), or nil when the data is malformed or answers another request.
    static func parseMappedAddress(_ data: Data, transactionID: [UInt8]) -> String? {
        let bytes = [UInt8](data)
        guard bytes.count >= 20, bytes[0] == 0x01, bytes[1] == 0x01,
              Array(bytes[4..<8]) == magicCookie,
              Array(bytes[8..<20]) == transactionID else { return nil }
        let end = min(bytes.count, 20 + (Int(bytes[2]) << 8 | Int(bytes[3])))

        var xored: String?
        var plain: String?
        var index = 20
        while index + 4 <= end {
            let type = Int(bytes[index]) << 8 | Int(bytes[index + 1])
            let length = Int(bytes[index + 2]) << 8 | Int(bytes[index + 3])
            let start = index + 4
            guard start + length <= end else { break }
            let value = Array(bytes[start..<start + length])
            if type == 0x0020 { xored = address(from: value, xorKey: magicCookie + transactionID) }
            if type == 0x0001 { plain = address(from: value, xorKey: nil) }
            index = start + (length + 3) / 4 * 4   // attributes are padded to 4 bytes
        }
        return xored ?? plain
    }

    /// Reads "reserved, family, port (2), address" and undoes the XOR when a key is given.
    private static func address(from value: [UInt8], xorKey: [UInt8]?) -> String? {
        guard value.count >= 4 else { return nil }
        let size: Int
        switch value[1] {
        case 0x01: size = 4
        case 0x02: size = 16
        default: return nil
        }
        guard value.count >= 4 + size else { return nil }
        var raw = Array(value[4..<4 + size])
        if let xorKey {
            for i in 0..<size { raw[i] ^= xorKey[i] }
        }
        return normalized(Data(raw))
    }

    private static func normalized(_ raw: Data) -> String? {
        if let v4 = IPv4Address(raw) { return "\(v4)" }
        if let v6 = IPv6Address(raw) { return "\(v6)" }
        return nil
    }

    /// Compares two textual addresses by value, so "2001:db8::1" and "2001:0db8:0:0:0:0:0:1" match.
    static func sameAddress(_ a: String, _ b: String) -> Bool {
        if let x = IPv4Address(a), let y = IPv4Address(b) { return x == y }
        if let x = IPv6Address(a), let y = IPv6Address(b) { return x == y }
        return false
    }

    /// Decides the leak status from what websites see (over HTTPS) and what STUN saw (over UDP).
    /// An address only counts as a leak when it differs from the one in the same family.
    static func decide(https4: String?, https6: String?, stun4: String?, stun6: String?) -> LeakStatus {
        var compared = false
        if let stun4, let https4 {
            compared = true
            if !sameAddress(stun4, https4) { return .leaking(stun4) }
        }
        if let stun6 {
            if let https6 {
                compared = true
                if !sameAddress(stun6, https6) { return .leaking(stun6) }
            } else if https4 != nil {
                // The network works, websites see no IPv6 address, yet UDP leaves over IPv6.
                return .leaking(stun6)
            }
        }
        return compared ? LeakStatus.none : .unknown
    }

    /// Asks a STUN server which address it sees us on, over IPv4 or IPv6. Nil if it does not answer.
    static func probe(family: IPFamily, host: String = "stun.l.google.com", port: UInt16 = 19302,
                      timeout: TimeInterval = 3) async -> String? {
        for _ in 0..<2 {   // UDP can be lost: one retry
            if let found = await probeOnce(family: family, host: host, port: port, timeout: timeout) {
                return found
            }
            if Task.isCancelled { return nil }
        }
        return nil
    }

    private static func probeOnce(family: IPFamily, host: String, port: UInt16,
                                  timeout: TimeInterval) async -> String? {
        let parameters = NWParameters.udp
        if let ip = parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options {
            ip.version = family == .v4 ? .v4 : .v6
        }
        guard let nwPort = NWEndpoint.Port(rawValue: port) else { return nil }
        let connection = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: parameters)
        let transactionID = (0..<12).map { _ in UInt8.random(in: 0...255) }
        let queue = DispatchQueue(label: "stun.probe")

        return await withCheckedContinuation { continuation in
            let once = Once()
            let finish: @Sendable (String?) -> Void = { value in
                guard once.claim() else { return }
                connection.cancel()
                continuation.resume(returning: value)
            }
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    connection.send(content: bindingRequest(transactionID: transactionID),
                                    completion: .contentProcessed { error in
                        if error != nil { finish(nil) }
                    })
                    connection.receiveMessage { data, _, _, error in
                        if let data, error == nil {
                            finish(parseMappedAddress(data, transactionID: transactionID))
                        } else {
                            finish(nil)
                        }
                    }
                case .failed, .cancelled:
                    finish(nil)
                default:
                    break
                }
            }
            queue.asyncAfter(deadline: .now() + timeout) { finish(nil) }
            connection.start(queue: queue)
        }
    }
}

/// Lets only the first caller through, so a continuation is resumed once.
private final class Once: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false

    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if done { return false }
        done = true
        return true
    }
}
