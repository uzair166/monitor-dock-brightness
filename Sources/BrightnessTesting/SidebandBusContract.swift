import BrightnessCore
import BrightnessKit
import Foundation

/// Behaviour every `SidebandBus` must show, checked against both the simulated hub and real hardware.
/// Each check returns a list of failures (empty means it holds) so both test suites report them the same way.
public struct SidebandBusContract: Sendable {
    public let bus: any SidebandBus
    public let monitorPort: HubPort

    public init(bus: any SidebandBus, monitorPort: HubPort) {
        self.bus = bus
        self.monitorPort = monitorPort
    }

    public static let checks: [(name: String, run: @Sendable (SidebandBusContract) throws -> [String])] = [
        ("linkAddressListsTheMonitorPort", { try $0.linkAddressListsTheMonitorPort() }),
        ("replyStaysUntilAcknowledged", { try $0.replyStaysUntilAcknowledged() }),
        ("corruptFrameGetsNoReply", { try $0.corruptFrameGetsNoReply() }),
        ("readsBrightnessThroughTheHub", { try $0.readsBrightnessThroughTheHub() }),
        ("writeIsReadBack", { try $0.writeIsReadBack() }),
    ]

    func linkAddressListsTheMonitorPort() throws -> [String] {
        guard let body = try exchange(.linkAddress) else { return ["no complete LINK_ADDRESS reply"] }
        let ports = LinkAddress.sinkPorts(in: body)
        return ports.contains(monitorPort) ? [] : ["monitor port \(monitorPort.number) missing from \(ports)"]
    }

    func replyStaysUntilAcknowledged() throws -> [String] {
        try drain()
        try bus.send(SidebandRequest.readVCP(.brightness, port: monitorPort).frame(sequence: .zero))
        guard try waitForReply() else { return ["no reply"] }
        let first = try bus.readReply()
        let again = try bus.readReply()
        try bus.acknowledgeReply()
        return first == again ? [] : ["reply window changed before acknowledgement"]
    }

    func corruptFrameGetsNoReply() throws -> [String] {
        try drain()
        var frame = SidebandRequest.linkAddress.frame(sequence: .zero)
        frame[frame.count - 1] ^= 0xFF
        try bus.send(frame)
        return try waitForReply(attempts: 20) ? ["hub answered a frame with a bad body checksum"] : []
    }

    func readsBrightnessThroughTheHub() throws -> [String] {
        switch try readVCP(.brightness) {
        case .success(let value): return value.current <= value.maximum ? [] : ["current above maximum: \(value)"]
        case .failure(let error): return ["read failed: \(error)"]
        }
    }

    func writeIsReadBack() throws -> [String] {
        guard case .success(let original) = try readVCP(.brightness) else { return ["initial read failed"] }
        let target = original.current == 0 ? 1 : original.current - 1
        defer { _ = try? exchange(.writeVCP(.brightness, original.current, port: monitorPort)) }
        guard let ack = try exchange(.writeVCP(.brightness, target, port: monitorPort)) else { return ["no write ack"] }
        guard SidebandRequest.writeVCP(.brightness, target, port: monitorPort).isAcknowledged(by: ack) else {
            return ["write not acknowledged: \(ack)"]
        }
        guard case .success(let readBack) = try readVCP(.brightness) else { return ["read-back failed"] }
        return readBack.current == target ? [] : ["wrote \(target), read back \(readBack.current)"]
    }

    private func readVCP(_ code: VCPCode) throws -> Result<VCPValue, DDCReplyError> {
        let request = SidebandRequest.readVCP(code, port: monitorPort)
        guard let body = try exchange(request), let data = request.i2cData(from: body) else {
            return .failure(.malformed)
        }
        return DDCReply.decode(data, for: code)
    }

    private func exchange(_ request: SidebandRequest) throws -> [UInt8]? {
        try drain()
        try bus.send(request.frame(sequence: .zero))
        var assembler = SidebandReplyAssembler()
        for _ in 0..<8 {
            guard try waitForReply() else { return nil }
            let step = assembler.add(try bus.readReply())
            try bus.acknowledgeReply()
            switch step {
            case .needMore: continue
            case .complete(let body): return body
            case .failed: return nil
            }
        }
        return nil
    }

    private func drain() throws {
        for _ in 0..<8 where try bus.replyReady() {
            try bus.acknowledgeReply()
        }
    }

    private func waitForReply(attempts: Int = 100) throws -> Bool {
        for _ in 0..<attempts {
            if try bus.replyReady() { return true }
            Thread.sleep(forTimeInterval: 0.005)
        }
        return false
    }
}
