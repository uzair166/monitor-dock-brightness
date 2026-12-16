import IOKit
import os

/// `SidebandBus` over a DisplayPort device's DPCD. The DPCD addresses are fixed here and nowhere else, which
/// is what keeps every other hub register out of reach.
final class IOKitSidebandBus: SidebandBus {
    private enum Register {
        static let downRequest: UInt32 = 0x1000
        static let downReply: UInt32 = 0x1400
        static let eventStatus: UInt32 = 0x2003
        static let mstCapability: UInt32 = 0x0021
    }

    private static let downReplyReady: UInt8 = 0x10
    private static let windowLength = 48

    private let device: OSAllocatedUnfairLock<CFTypeRef>
    private let api: PrivateIOKit

    /// A bus for `service` (a `DCPDPDeviceProxy`) if it is an MST-capable branch device, otherwise nil.
    init?(service: io_service_t, api: PrivateIOKit) {
        guard let device = api.dpDeviceCreate(kCFAllocatorDefault, service)?.takeRetainedValue() else { return nil }
        var capability: UInt8 = 0
        guard api.readDPCD(device, Register.mstCapability, &capability, 1) == kIOReturnSuccess,
              capability & 1 != 0 else { return nil }
        self.device = OSAllocatedUnfairLock(uncheckedState: device)
        self.api = api
    }

    func send(_ frame: [UInt8]) throws(BusError) {
        var bytes = frame
        try check(bytes.withUnsafeMutableBytes { buffer in
            device.withLockUnchecked { api.writeDPCD($0, Register.downRequest, buffer.baseAddress!, UInt32(buffer.count)) }
        })
    }

    func replyReady() throws(BusError) -> Bool {
        try readByte(Register.eventStatus) & Self.downReplyReady != 0
    }

    func readReply() throws(BusError) -> [UInt8] {
        var window = [UInt8](repeating: 0, count: Self.windowLength)
        try check(window.withUnsafeMutableBytes { buffer in
            device.withLockUnchecked { api.readDPCD($0, Register.downReply, buffer.baseAddress!, UInt32(buffer.count)) }
        })
        return window
    }

    func acknowledgeReply() throws(BusError) {
        var flag = Self.downReplyReady
        try check(device.withLockUnchecked { api.writeDPCD($0, Register.eventStatus, &flag, 1) })
    }

    private func readByte(_ register: UInt32) throws(BusError) -> UInt8 {
        var value: UInt8 = 0
        try check(device.withLockUnchecked { api.readDPCD($0, register, &value, 1) })
        return value
    }

    private func check(_ status: IOReturn) throws(BusError) {
        guard status == kIOReturnSuccess else { throw .io(code: status) }
    }
}

public enum SidebandBuses {
    /// Every MST-capable DisplayPort device currently attached. Empty if the private API is unavailable.
    public static func discover() -> [any SidebandBus] {
        guard let api = PrivateIOKit.shared else { return [] }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPDPDeviceProxy"), &iterator)
            == kIOReturnSuccess else { return [] }
        defer { IOObjectRelease(iterator) }
        var buses: [any SidebandBus] = []
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            if let bus = IOKitSidebandBus(service: service, api: api) { buses.append(bus) }
        }
        return buses
    }
}
