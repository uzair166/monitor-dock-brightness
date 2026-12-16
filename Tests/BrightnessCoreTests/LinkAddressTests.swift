import Testing
@testable import BrightnessCore

@Suite struct LinkAddressTests {
    static let zeroGUID = [UInt8](repeating: 0, count: 16)

    /// The reply a Synaptics hub in a Humanscale M/Connect dock sent, with one monitor on port 1.
    static let capturedReply: [UInt8] = [0x01] + zeroGUID + [0x04]
        + [0x90, 0xC0]
        + [0x31, 0x40, 0x14] + zeroGUID + [0x11]
        + [0x02, 0x00, 0x00] + zeroGUID + [0x00]
        + [0x03, 0x00, 0x00] + zeroGUID + [0x00]

    @Test func findsTheMonitorPortInAReplyCapturedFromARealHub() {
        #expect(LinkAddress.sinkPorts(in: Self.capturedReply) == [HubPort(1)])
    }

    @Test func encodesTheRequestBody() {
        #expect(LinkAddress.requestBody == [0x01])
    }

    @Test(arguments: [
        (UInt8(3), true), (4, true), (0, false), (1, false), (2, false),
    ])
    func onlySinksAndLegacyConvertersCount(peerType: UInt8, isSink: Bool) {
        let reply = Self.reply(outputs: [(port: 2, peerType: peerType, plugged: true)])
        #expect(LinkAddress.sinkPorts(in: reply) == (isSink ? [HubPort(2)] : []))
    }

    @Test func ignoresUnpluggedSinks() {
        let reply = Self.reply(outputs: [(port: 1, peerType: 3, plugged: false)])
        #expect(LinkAddress.sinkPorts(in: reply).isEmpty)
    }

    @Test func listsEveryMonitorOnAHubWithSeveral() {
        let reply = Self.reply(outputs: [(1, 3, true), (2, 0, false), (3, 4, true)])
        #expect(LinkAddress.sinkPorts(in: reply) == [HubPort(1), HubPort(3)])
    }

    @Test func toleratesEveryTruncationWithoutCrashing() {
        for length in 0..<Self.capturedReply.count {
            let ports = LinkAddress.sinkPorts(in: Array(Self.capturedReply.prefix(length)))
            #expect(ports.isEmpty || ports == [HubPort(1)])
        }
    }

    @Test func rejectsAReplyToADifferentRequest() {
        var reply = Self.capturedReply
        reply[0] = 0x22
        #expect(LinkAddress.sinkPorts(in: reply).isEmpty)
    }

    static func reply(outputs: [(port: UInt8, peerType: UInt8, plugged: Bool)]) -> [UInt8] {
        var bytes: [UInt8] = [0x01] + zeroGUID + [UInt8(outputs.count + 1), 0x90, 0xC0]
        for output in outputs {
            bytes += [output.peerType << 4 | output.port, output.plugged ? 0x40 : 0x00, 0x14] + zeroGUID + [0x11]
        }
        return bytes
    }
}
