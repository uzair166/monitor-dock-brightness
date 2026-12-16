import Darwin
import IOKit

/// The private IOKit display-transport calls, resolved at runtime. They are not in the SDK headers, so the
/// whole table is either present or absent; nothing else in the app names these symbols (ARCHITECTURE D3).
struct PrivateIOKit: Sendable {
    typealias CreateWithService = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?
    typealias DPCDTransfer = @convention(c) (CFTypeRef, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn
    typealias I2CTransfer = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn

    let dpDeviceCreate: CreateWithService
    let readDPCD: DPCDTransfer
    let writeDPCD: DPCDTransfer
    let avServiceCreate: CreateWithService
    let readI2C: I2CTransfer
    let writeI2C: I2CTransfer

    static let shared: PrivateIOKit? = load()

    private static func load() -> PrivateIOKit? {
        guard let handle = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW) else { return nil }
        func symbol<T>(_ name: String, as _: T.Type) -> T? {
            dlsym(handle, name).map { unsafeBitCast($0, to: T.self) }
        }
        guard
            let dpDeviceCreate = symbol("IODPDeviceCreateWithService", as: CreateWithService.self),
            let readDPCD = symbol("IODPDeviceReadDPCD", as: DPCDTransfer.self),
            let writeDPCD = symbol("IODPDeviceWriteDPCD", as: DPCDTransfer.self),
            let avServiceCreate = symbol("IOAVServiceCreateWithService", as: CreateWithService.self),
            let readI2C = symbol("IOAVServiceReadI2C", as: I2CTransfer.self),
            let writeI2C = symbol("IOAVServiceWriteI2C", as: I2CTransfer.self)
        else { return nil }
        return PrivateIOKit(dpDeviceCreate: dpDeviceCreate, readDPCD: readDPCD, writeDPCD: writeDPCD,
                            avServiceCreate: avServiceCreate, readI2C: readI2C, writeI2C: writeI2C)
    }
}
