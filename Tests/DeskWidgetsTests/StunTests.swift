import Foundation
import Testing
@testable import DeskWidgets

struct StunTests {
    let txid: [UInt8] = Array(1...12)

    /// A Binding Success Response carrying one attribute.
    func response(type: UInt16, value: [UInt8], txid: [UInt8]? = nil) -> Data {
        let padded = value + [UInt8](repeating: 0, count: (4 - value.count % 4) % 4)
        let length = UInt16(4 + padded.count)
        var bytes: [UInt8] = [0x01, 0x01, UInt8(length >> 8), UInt8(length & 0xFF)]
        bytes += Stun.magicCookie
        bytes += txid ?? self.txid
        bytes += [UInt8(type >> 8), UInt8(type & 0xFF), UInt8(value.count >> 8), UInt8(value.count & 0xFF)]
        bytes += padded
        return Data(bytes)
    }

    @Test func requestIsTwentyBytesWithCookieAndTransactionID() {
        let data = Stun.bindingRequest(transactionID: txid)
        #expect([UInt8](data) == [0x00, 0x01, 0x00, 0x00, 0x21, 0x12, 0xA4, 0x42] + txid)
    }

    @Test func parsesXorMappedIPv4() {
        let ip: [UInt8] = [203, 0, 113, 9]
        let xored = zip(ip, Stun.magicCookie).map { $0 ^ $1 }
        let data = response(type: 0x0020, value: [0, 0x01, 0xAA, 0xBB] + xored)
        #expect(Stun.parseMappedAddress(data, transactionID: txid) == "203.0.113.9")
    }

    @Test func parsesXorMappedIPv6() throws {
        let ip: [UInt8] = [0x20, 0x01, 0x0D, 0xB8, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1]
        let xored = zip(ip, Stun.magicCookie + txid).map { $0 ^ $1 }
        let data = response(type: 0x0020, value: [0, 0x02, 0, 0] + xored)
        let parsed = try #require(Stun.parseMappedAddress(data, transactionID: txid))
        #expect(Stun.sameAddress(parsed, "2001:db8::1"))
    }

    @Test func fallsBackToPlainMappedAddress() {
        let data = response(type: 0x0001, value: [0, 0x01, 0x12, 0x34, 198, 51, 100, 7])
        #expect(Stun.parseMappedAddress(data, transactionID: txid) == "198.51.100.7")
    }

    @Test func rejectsAnswerToAnotherRequest() {
        let xored = zip([203, 0, 113, 9] as [UInt8], Stun.magicCookie).map { $0 ^ $1 }
        let other = [UInt8](repeating: 9, count: 12)
        let data = response(type: 0x0020, value: [0, 0x01, 0, 0] + xored, txid: other)
        #expect(Stun.parseMappedAddress(data, transactionID: txid) == nil)
    }

    @Test func rejectsMalformedData() {
        #expect(Stun.parseMappedAddress(Data(), transactionID: txid) == nil)
        #expect(Stun.parseMappedAddress(Data([0x01, 0x01, 0x00]), transactionID: txid) == nil)
        // The attribute claims more bytes than the message has.
        var bytes = [UInt8](response(type: 0x0020, value: [0, 0x01, 0, 0, 1, 2, 3, 4]))
        bytes[23] = 0xFF
        #expect(Stun.parseMappedAddress(Data(bytes), transactionID: txid) == nil)
    }

    @Test func sameAddressComparesByValue() {
        #expect(Stun.sameAddress("2001:db8::1", "2001:0db8:0:0:0:0:0:1"))
        #expect(!Stun.sameAddress("1.2.3.4", "1.2.3.5"))
        #expect(!Stun.sameAddress("1.2.3.4", "2001:db8::1"))
    }
}

struct LeakDecisionTests {
    @Test func sameAddressIsNoLeak() {
        #expect(Stun.decide(https4: "1.1.1.1", https6: nil, stun4: "1.1.1.1", stun6: nil) == .none)
    }

    @Test func differentIPv4IsALeak() {
        #expect(Stun.decide(https4: "1.1.1.1", https6: nil, stun4: "9.9.9.9", stun6: nil) == .leaking("9.9.9.9"))
    }

    @Test func ipv6WhenWebsitesSeeNoneIsALeak() {
        #expect(Stun.decide(https4: "1.1.1.1", https6: nil, stun4: "1.1.1.1", stun6: "2001:db8::5")
                == .leaking("2001:db8::5"))
    }

    @Test func matchingIPv6IsNoLeak() {
        #expect(Stun.decide(https4: "1.1.1.1", https6: "2001:db8::5", stun4: "1.1.1.1", stun6: "2001:0db8::5")
                == .none)
    }

    @Test func noStunAnswerIsUnknown() {
        #expect(Stun.decide(https4: "1.1.1.1", https6: nil, stun4: nil, stun6: nil) == .unknown)
    }

    @Test func websiteLookupFailureIsUnknownNotALeak() {
        #expect(Stun.decide(https4: nil, https6: nil, stun4: "9.9.9.9", stun6: nil) == .unknown)
    }
}

struct FlagTests {
    @Test func flagEmoji() {
        #expect(Flag.emoji("DE") == "🇩🇪")
        #expect(Flag.emoji("ir") == "🇮🇷")
        #expect(Flag.emoji("") == "🌐")
        #expect(Flag.emoji("D1") == "🌐")
    }
}
