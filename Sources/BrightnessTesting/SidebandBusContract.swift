import BrightnessCore
import BrightnessKit
import Foundation

/// Behaviour every `SidebandBus` must show, checked against both the simulated hub and real hardware.
/// The first group pins down the raw mailbox facts the tunnel relies on; the second proves the tunnel works
/// end to end over that bus. Each check returns its failures (empty means it holds).
public struct SidebandBusContract: Sendable {
    public let bus: any SidebandBus
    public let monitorPort: HubPort

    public init(bus: any SidebandBus, monitorPort: HubPort) {
        self.bus = bus
        self.monitorPort = monitorPort
    }

    public typealias Check = @Sendable (SidebandBusContract) throws -> [String]

    public static let checks: [(name: String, run: Check)] = [
        ("replyArrivesWithOurSequenceNumber", { try $0.replyArrivesWithOurSequenceNumber() }),
        ("windowKeepsItsLastChunkAfterAcknowledgement", { try $0.windowKeepsItsLastChunkAfterAcknowledgement() }),
        ("corruptFrameIsRejectedAsACRCFailure", { try $0.corruptFrameIsRejectedAsACRCFailure() }),
        ("tunnelFindsTheMonitorPort", { try $0.tunnelFindsTheMonitorPort() }),
        ("tunnelReadsBrightness", { try $0.tunnelReadsBrightness() }),
        ("tunnelWriteIsReadBack", { try $0.tunnelWriteIsReadBack() }),
    ]

    func replyArrivesWithOurSequenceNumber() throws -> [String] {
        var failures: [String] = []
        for sequence in [SequenceBit.zero, .one, .zero, .one] {
            var exchange = SidebandExchange(request: .linkAddress, sequence: sequence,
                                            windowBeforeSending: try bus.readReply())
            try bus.send(exchange.frame)
            if try complete(&exchange) == nil { failures.append("no reply carrying sequence \(sequence)") }
        }
        return failures
    }

    func windowKeepsItsLastChunkAfterAcknowledgement() throws -> [String] {
        let tunnel = SidebandTunnel(bus: bus)
        _ = try tunnel.read(.brightness, port: monitorPort)
        let after = try bus.readReply()
        try bus.acknowledgeReply()
        let again = try bus.readReply()
        guard SidebandFrame.decodeChunk(after) != nil else { return ["window empty after a completed exchange"] }
        return after == again ? [] : ["window changed after an acknowledgement with nothing pending"]
    }

    func corruptFrameIsRejectedAsACRCFailure() throws -> [String] {
        var frame = SidebandRequest.linkAddress.frame(sequence: .one)
        frame[frame.count - 1] ^= 0xFF
        try bus.send(frame)
        let crcFailure: UInt8 = 0x03
        for _ in 0..<150 {
            let window = try bus.readReply()
            if let body = SidebandFrame.decodeChunk(window).map({ Array($0.body) }),
               body.count >= 18, body[0] == 0x81, body[17] == crcFailure {
                try bus.acknowledgeReply()
                return []
            }
            Thread.sleep(forTimeInterval: 0.002)
        }
        return ["no NAK with reason CRC_FAILURE"]
    }

    func tunnelFindsTheMonitorPort() throws -> [String] {
        let ports = try SidebandTunnel(bus: bus).sinkPorts()
        return ports.contains(monitorPort) ? [] : ["monitor port \(monitorPort.number) missing from \(ports)"]
    }

    func tunnelReadsBrightness() throws -> [String] {
        let value = try SidebandTunnel(bus: bus).read(.brightness, port: monitorPort)
        return value.current <= value.maximum && value.maximum > 0 ? [] : ["implausible value \(value)"]
    }

    func tunnelWriteIsReadBack() throws -> [String] {
        let tunnel = SidebandTunnel(bus: bus)
        let original = try tunnel.read(.brightness, port: monitorPort)
        let target = original.current == 0 ? 1 : original.current - 1
        defer { try? tunnel.write(.brightness, original.current, port: monitorPort) }
        try tunnel.write(.brightness, target, port: monitorPort)
        let readBack = try tunnel.read(.brightness, port: monitorPort)
        return readBack.current == target ? [] : ["wrote \(target), read back \(readBack.current)"]
    }

    private func complete(_ exchange: inout SidebandExchange) throws -> [UInt8]? {
        for _ in 0..<600 {
            switch exchange.observe(ready: try bus.replyReady(), window: try bus.readReply()) {
            case .waiting: Thread.sleep(forTimeInterval: 0.002)
            case .acknowledge: try bus.acknowledgeReply()
            case .complete(let body):
                try bus.acknowledgeReply()
                return body
            case .failed: return nil
            }
        }
        return nil
    }
}
