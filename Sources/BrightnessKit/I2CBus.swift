import BrightnessCore
import IOKit
import os

/// A display's DDC channel as macOS exposes it for directly connected monitors (IOAVService I2C).
public protocol I2CBus: Sendable {
    /// Sends a DDC/CI frame (starting at the 0x51 source byte) to the monitor.
    func write(_ message: DDCMessage) throws(BusError)
    /// Reads `count` bytes of the monitor's reply.
    func read(count: Int) throws(BusError) -> [UInt8]
}

/// DDC/CI over a direct connection: write the request, wait the 40 ms the standard requires, read the reply.
public struct DirectDDC: Sendable {
    private static let replyDelay: UInt32 = 40_000
    private static let vcpReplyLength = 11

    private let bus: any I2CBus
    private let pause: any Pause
    private let attempts: Int

    public init(bus: any I2CBus, pause: any Pause = ThreadPause(), attempts: Int = 3) {
        self.bus = bus
        self.pause = pause
        self.attempts = max(1, attempts)
    }

    public func read(_ code: VCPCode) throws(TunnelError) -> VCPValue {
        var lastError = TunnelError.noReply
        for attempt in 1...attempts {
            switch readOnce(code) {
            case .success(let value): return value
            case .failure(.ddc(.unsupportedCode)): throw .ddc(.unsupportedCode)
            case .failure(let error):
                lastError = error
                if attempt < attempts { pause.pause(microseconds: Self.replyDelay) }
            }
        }
        throw lastError
    }

    private func readOnce(_ code: VCPCode) -> Result<VCPValue, TunnelError> {
        do throws(BusError) {
            try bus.write(.getVCP(code))
            pause.pause(microseconds: Self.replyDelay)
            return DDCReply.decode(try bus.read(count: Self.vcpReplyLength), for: code).mapError { .ddc($0) }
        } catch {
            return .failure(.bus(error))
        }
    }

    public func write(_ code: VCPCode, _ value: UInt16) throws(TunnelError) {
        do throws(BusError) {
            try bus.write(.setVCP(code, value))
        } catch {
            throw .bus(error)
        }
    }
}

final class IOKitI2CBus: I2CBus {
    private static let ddcAddress: UInt32 = 0x37
    private static let hostSubaddress: UInt32 = 0x51

    private let service: OSAllocatedUnfairLock<CFTypeRef>
    private let api: PrivateIOKit

    init?(service: io_service_t, api: PrivateIOKit) {
        guard let av = api.avServiceCreate(kCFAllocatorDefault, service)?.takeRetainedValue() else { return nil }
        self.service = OSAllocatedUnfairLock(uncheckedState: av)
        self.api = api
    }

    func write(_ message: DDCMessage) throws(BusError) {
        var payload = Array(message.bytes.dropFirst())
        let status = payload.withUnsafeMutableBytes { buffer in
            service.withLockUnchecked {
                api.writeI2C($0, Self.ddcAddress, Self.hostSubaddress, buffer.baseAddress!, UInt32(buffer.count))
            }
        }
        guard status == kIOReturnSuccess else { throw .io(code: status) }
    }

    func read(count: Int) throws(BusError) -> [UInt8] {
        var reply = [UInt8](repeating: 0, count: count)
        let status = reply.withUnsafeMutableBytes { buffer in
            service.withLockUnchecked {
                api.readI2C($0, Self.ddcAddress, Self.hostSubaddress, buffer.baseAddress!, UInt32(buffer.count))
            }
        }
        guard status == kIOReturnSuccess else { throw .io(code: status) }
        return reply
    }
}
