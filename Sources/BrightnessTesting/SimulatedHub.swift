import BrightnessCore
import BrightnessKit
import os

/// An in-memory MST hub that speaks real sideband frames, modelled on a Synaptics hub in single-stream mode:
/// it rejects frames with bad checksums (NAK, CRC_FAILURE), answers LINK_ADDRESS and REMOTE_I2C requests, splits replies into
/// 48-byte chunks delivered one per acknowledgement. Like the real hub, the window keeps its last contents
/// after acknowledgement, and the ready flag can be lost (macOS may clear it first; `loseReadyFlags`).
public final class SimulatedHub: SidebandBus {
    private struct State {
        var monitors: [HubPort: SimulatedMonitor]
        var pendingChunks: [[UInt8]] = []
        var window: [UInt8] = Array(repeating: 0, count: 48)
        var ready = false
        var loseReadyFlags = false
        var replyLatencyPolls = 0
        var pollsUntilReply = 0
        var requestsSeen = 0
        var failNextSends = 0
    }

    private static let window = 48
    private static let chunkBodyCapacity = window - 4
    private let state: OSAllocatedUnfairLock<State>

    public init(monitors: [HubPort: SimulatedMonitor]) {
        state = OSAllocatedUnfairLock(initialState: State(monitors: monitors))
    }

    public var requestsSeen: Int { state.withLock { $0.requestsSeen } }

    /// Delays each reply until the window has been polled `polls` times, like a real hub that takes a few
    /// milliseconds to answer. A request sent meanwhile replaces the one still being answered.
    public func replyAfter(polls: Int) { state.withLock { $0.replyLatencyPolls = polls } }

    /// Simulates macOS servicing the reply interrupt first: the ready flag never stays up.
    public func loseReadyFlags() { state.withLock { $0.loseReadyFlags = true } }

    /// Makes the next `count` sends fail like a transient AUX error.
    public func failNextSends(_ count: Int) { state.withLock { $0.failNextSends = count } }

    public func send(_ frame: [UInt8]) throws(BusError) {
        let failed = state.withLock { state -> Bool in
            guard state.failNextSends == 0 else {
                state.failNextSends -= 1
                return true
            }
            state.requestsSeen += 1
            guard let chunk = SidebandFrame.decodeChunk(frame), chunk.starts, chunk.ends else {
                guard frame.count > 3 else { return false }
                state.pendingChunks = Self.chunks(of: Self.crcFailure(requestType: frame[3]),
                                                  sequence: frame[2] & 0x10 != 0 ? .one : .zero)
                Self.deliverNext(&state)
                return false
            }
            guard let reply = Self.reply(to: Array(chunk.body), monitors: state.monitors) else { return false }
            state.pendingChunks = Self.chunks(of: reply, sequence: chunk.sequence)
            state.pollsUntilReply = state.replyLatencyPolls
            if state.pollsUntilReply == 0 { Self.deliverNext(&state) }
            return false
        }
        if failed { throw .io(code: -1) }
    }

    public func replyReady() throws(BusError) -> Bool { state.withLock { Self.poll(&$0).ready } }

    public func readReply() throws(BusError) -> [UInt8] { state.withLock { Self.poll(&$0).window } }

    private static func poll(_ state: inout State) -> State {
        if state.pollsUntilReply > 0 {
            state.pollsUntilReply -= 1
            if state.pollsUntilReply == 0 { deliverNext(&state) }
        }
        return state
    }

    public func acknowledgeReply() throws(BusError) {
        state.withLock { state in
            guard state.ready || state.loseReadyFlags else { return }
            state.ready = false
            Self.deliverNext(&state)
        }
    }

    private static func deliverNext(_ state: inout State) {
        guard !state.pendingChunks.isEmpty else { return }
        let chunk = state.pendingChunks.removeFirst()
        state.window = chunk + Array(repeating: 0, count: window - chunk.count)
        state.ready = !state.loseReadyFlags
    }

    private static func reply(to body: [UInt8], monitors: [HubPort: SimulatedMonitor]) -> [UInt8]? {
        var reader = Reader(body)
        switch reader.next() {
        case 0x01:
            return linkAddressReply(ports: monitors.keys.sorted { $0.number < $1.number })
        case 0x22:
            guard let portByte = reader.next(), portByte & 0x0F == 1, reader.next() == 0x37,
                  let length = reader.next(), let request = reader.take(Int(length)),
                  reader.next() != nil, reader.next() == 0x37, let readLength = reader.next() else { return nil }
            let port = HubPort(portByte >> 4)
            guard let monitor = monitors[port] else { return [UInt8(0x80 | 0x22)] + [UInt8](repeating: 0, count: 17) }
            monitor.receive(request)
            let data = monitor.read(count: Int(readLength))
            return [0x22, port.number, UInt8(data.count)] + data
        case 0x23:
            guard let portByte = reader.next(), reader.next() == 0x37, let length = reader.next(),
                  let request = reader.take(Int(length)) else { return nil }
            let port = HubPort(portByte >> 4)
            guard let monitor = monitors[port] else { return [UInt8(0x80 | 0x23)] + [UInt8](repeating: 0, count: 17) }
            monitor.receive(request)
            return [0x23, port.number]
        default:
            return nil
        }
    }

    /// What a real Synaptics hub sends for a frame with a bad checksum: NAK, zero GUID, reason CRC_FAILURE.
    private static func crcFailure(requestType: UInt8) -> [UInt8] {
        [0x80 | requestType] + Array(repeating: 0, count: 16) + [0x03, 0x00]
    }

    private static func linkAddressReply(ports: [HubPort]) -> [UInt8] {
        let guid = [UInt8](repeating: 0, count: 16)
        var body: [UInt8] = [0x01] + guid + [UInt8(ports.count + 1), 0x90, 0xC0]
        for port in ports {
            body += [0x30 | port.number, 0x40, 0x14] + guid + [0x11]
        }
        return body
    }

    private static func chunks(of body: [UInt8], sequence: SequenceBit) -> [[UInt8]] {
        let parts = stride(from: 0, to: body.count, by: chunkBodyCapacity).map {
            Array(body[$0..<min($0 + chunkBodyCapacity, body.count)])
        }
        return parts.enumerated().map { index, part in
            SidebandFrame.encodeChunk(body: part, sequence: sequence,
                                      starts: index == 0, ends: index == parts.count - 1)
        }
    }

    private struct Reader {
        private let bytes: [UInt8]
        private var offset = 0
        init(_ bytes: [UInt8]) { self.bytes = bytes }
        mutating func next() -> UInt8? { take(1)?.first }
        mutating func take(_ count: Int) -> [UInt8]? {
            guard offset + count <= bytes.count else { return nil }
            defer { offset += count }
            return Array(bytes[offset..<(offset + count)])
        }
    }
}

/// A DDC/CI monitor: a table of VCP features, answering get/set requests with checksummed replies.
public final class SimulatedMonitor: Sendable {
    private struct State {
        var features: [UInt8: VCPValue]
        var outbox: [UInt8] = []
        var writes: [(code: VCPCode, value: UInt16)] = []
    }

    private let state: OSAllocatedUnfairLock<State>

    public init(features: [VCPCode: VCPValue]) {
        state = OSAllocatedUnfairLock(initialState: State(
            features: Dictionary(uniqueKeysWithValues: features.map { ($0.key.rawValue, $0.value) })
        ))
    }

    public func value(of code: VCPCode) -> VCPValue? { state.withLock { $0.features[code.rawValue] } }

    public var writes: [(code: VCPCode, value: UInt16)] { state.withLock { $0.writes } }

    /// Receives a DDC/CI frame that starts at the 0x51 source byte. Corrupt frames are ignored, as monitors do.
    public func receive(_ frame: [UInt8]) {
        guard frame.count >= 4, frame[0] == 0x51, frame.reduce(0x6E, ^) == 0 else { return }
        let opcode = frame[2]
        let code = frame[3]
        state.withLock { state in
            switch opcode {
            case 0x01:
                state.outbox = Self.reply(code: code, value: state.features[code])
            case 0x03 where frame.count >= 7:
                guard let current = state.features[code] else { return }
                let requested = UInt16(frame[4]) << 8 | UInt16(frame[5])
                state.features[code] = VCPValue(current: min(requested, current.maximum), maximum: current.maximum)
                state.writes.append((VCPCode(code), requested))
            default:
                return
            }
        }
    }

    public func read(count: Int) -> [UInt8] {
        state.withLock { state in
            let bytes = state.outbox.isEmpty ? [0x6E, 0x80, 0xBE] : state.outbox
            state.outbox = []
            return Array((bytes + Array(repeating: 0, count: max(0, count - bytes.count))).prefix(count))
        }
    }

    private static func reply(code: UInt8, value: VCPValue?) -> [UInt8] {
        let unsupported: UInt8 = value == nil ? 1 : 0
        let maximum = value?.maximum ?? 0
        let current = value?.current ?? 0
        var bytes: [UInt8] = [0x6E, 0x88, 0x02, unsupported, code, 0x00,
                              UInt8(maximum >> 8), UInt8(maximum & 0xFF), UInt8(current >> 8), UInt8(current & 0xFF)]
        bytes.append(bytes.reduce(0x50, ^))
        return bytes
    }
}
