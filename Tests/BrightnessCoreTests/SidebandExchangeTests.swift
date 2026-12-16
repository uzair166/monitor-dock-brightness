import Testing
@testable import BrightnessCore

@Suite struct SidebandExchangeTests {
    static let read = SidebandRequest.readVCP(.brightness, port: HubPort(1))
    static let readReply: [UInt8] = [0x22, 0x01, 0x0B, 0x6E, 0x88, 0x02, 0x00, 0x10, 0x00, 0x00, 0x32, 0x00, 0x12, 0x84]

    static func window(_ body: [UInt8], sequence: SequenceBit, starts: Bool = true, ends: Bool = true) -> [UInt8] {
        let chunk = SidebandFrame.encodeChunk(body: body, sequence: sequence, starts: starts, ends: ends)
        return chunk + Array(repeating: 0, count: 48 - chunk.count)
    }

    @Test func completesOnAFreshReplyEvenWhenTheReadyFlagWasLost() {
        let stale = Self.window([0x01, 0x02], sequence: .one)
        var exchange = SidebandExchange(request: Self.read, sequence: .zero, windowBeforeSending: stale)
        #expect(exchange.observe(ready: false, window: Self.window(Self.readReply, sequence: .zero))
            == .complete(Self.readReply))
    }

    @Test func ignoresTheUnchangedWindowWhenTheFlagIsClear() {
        let stale = Self.window(Self.readReply, sequence: .zero)
        var exchange = SidebandExchange(request: Self.read, sequence: .zero, windowBeforeSending: stale)
        #expect(exchange.observe(ready: false, window: stale) == .waiting)
    }

    @Test func acceptsAnIdenticalReplyWhenTheHubRaisesTheFlag() {
        let previous = Self.window(Self.readReply, sequence: .zero)
        var exchange = SidebandExchange(request: Self.read, sequence: .zero, windowBeforeSending: previous)
        #expect(exchange.observe(ready: true, window: previous) == .complete(Self.readReply))
    }

    @Test func ignoresAReplyCarryingTheOtherSequenceNumber() {
        var exchange = SidebandExchange(request: Self.read, sequence: .zero, windowBeforeSending: [])
        #expect(exchange.observe(ready: true, window: Self.window(Self.readReply, sequence: .one)) == .waiting)
    }

    @Test func ignoresAReplyToADifferentKindOfRequest() {
        var exchange = SidebandExchange(request: Self.read, sequence: .zero, windowBeforeSending: [])
        #expect(exchange.observe(ready: true, window: Self.window([0x23, 0x01], sequence: .zero)) == .waiting)
    }

    @Test func ignoresGarbageInTheWindow() {
        var exchange = SidebandExchange(request: Self.read, sequence: .zero, windowBeforeSending: [])
        #expect(exchange.observe(ready: true, window: [UInt8](repeating: 0xA5, count: 48)) == .waiting)
    }

    @Test func walksAMultiChunkReplyAcknowledgingEachChunk() {
        let body = [UInt8(0x01)] + (1..<60).map { UInt8($0) }
        let first = Self.window(Array(body[0..<44]), sequence: .one, starts: true, ends: false)
        let second = Self.window(Array(body[44...]), sequence: .one, starts: false, ends: true)
        var exchange = SidebandExchange(request: .linkAddress, sequence: .one, windowBeforeSending: [])
        #expect(exchange.observe(ready: true, window: first) == .acknowledge)
        #expect(exchange.observe(ready: false, window: first) == .waiting)
        #expect(exchange.observe(ready: false, window: second) == .complete(body))
    }

    @Test func reportsANegativeAcknowledgement() {
        var exchange = SidebandExchange(request: Self.read, sequence: .zero, windowBeforeSending: [])
        let nak = Self.window([0xA2] + Array(repeating: 0, count: 17), sequence: .zero)
        #expect(exchange.observe(ready: true, window: nak) == .failed(.rejected))
    }
}
