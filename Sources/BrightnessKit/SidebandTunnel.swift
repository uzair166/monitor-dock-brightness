import BrightnessCore
import os

public protocol Pause: Sendable {
    func pause(microseconds: UInt32)
}

public struct ThreadPause: Pause {
    public init() {}
    public func pause(microseconds: UInt32) { usleep(microseconds) }
}

public enum TunnelError: Error, Equatable, Sendable {
    case noReply
    case rejected
    case bus(BusError)
    case ddc(DDCReplyError)
}

/// Carries DDC/CI to monitors behind an MST hub by exchanging sideband messages. One tunnel per hub;
/// exchanges are serialized because the hub has a single request/reply mailbox.
public final class SidebandTunnel: Sendable {
    private struct Limits {
        static let attempts = 3
        static let pollInterval: UInt32 = 2_000
        static let pollsPerChunk = 150
        static let maximumChunks = 8
        static let ddcAttempts = 3
        static let ddcRecovery: UInt32 = 50_000
    }

    private let bus: any SidebandBus
    private let pause: any Pause
    private let sequence = OSAllocatedUnfairLock(initialState: SequenceBit.zero)
    /// One lock for every tunnel in the process: a hub has a single mailbox, and tunnels are created per
    /// catalog read, so a per-tunnel lock would let two exchanges interleave.
    private static let mailbox = OSAllocatedUnfairLock()

    public init(bus: any SidebandBus, pause: any Pause = ThreadPause()) {
        self.bus = bus
        self.pause = pause
    }

    public func sinkPorts() throws(TunnelError) -> [HubPort] {
        LinkAddress.sinkPorts(in: try exchange(.linkAddress))
    }

    public func read(_ code: VCPCode, port: HubPort) throws(TunnelError) -> VCPValue {
        let request = SidebandRequest.readVCP(code, port: port)
        var lastError = DDCReplyError.malformed
        for attempt in 0..<Limits.ddcAttempts {
            if attempt > 0 { pause.pause(microseconds: Limits.ddcRecovery) }
            let data = request.i2cData(from: try exchange(request)) ?? []
            switch DDCReply.decode(data, for: code) {
            case .success(let value): return value
            case .failure(.unsupportedCode): throw .ddc(.unsupportedCode)
            case .failure(let error): lastError = error
            }
        }
        throw .ddc(lastError)
    }

    public func write(_ code: VCPCode, _ value: UInt16, port: HubPort) throws(TunnelError) {
        let request = SidebandRequest.writeVCP(code, value, port: port)
        guard request.isAcknowledged(by: try exchange(request)) else { throw .rejected }
    }

    func exchange(_ request: SidebandRequest) throws(TunnelError) -> [UInt8] {
        var lastError = TunnelError.noReply
        for _ in 0..<Limits.attempts {
            let bit = sequence.withLock { bit in
                defer { bit = bit.next }
                return bit
            }
            let outcome = Self.mailbox.withLock { attempt(request, sequence: bit) }
            switch outcome {
            case .success(let body): return body
            case .failure(.rejected): throw .rejected
            case .failure(let error): lastError = error
            }
        }
        throw lastError
    }

    private func attempt(_ request: SidebandRequest, sequence: SequenceBit) -> Result<[UInt8], TunnelError> {
        do throws(BusError) {
            var exchange = SidebandExchange(request: request, sequence: sequence, windowBeforeSending: try bus.readReply())
            try bus.send(exchange.frame)
            var polls = 0
            while polls < Limits.pollsPerChunk * Limits.maximumChunks {
                switch exchange.observe(ready: try bus.replyReady(), window: try bus.readReply()) {
                case .waiting:
                    polls += 1
                    pause.pause(microseconds: Limits.pollInterval)
                case .acknowledge:
                    try bus.acknowledgeReply()
                case .complete(let body):
                    try bus.acknowledgeReply()
                    return .success(body)
                case .failed(let error):
                    try bus.acknowledgeReply()
                    return .failure(error == .rejected ? .rejected : .noReply)
                }
            }
            return .failure(.noReply)
        } catch {
            return .failure(.bus(error))
        }
    }
}
