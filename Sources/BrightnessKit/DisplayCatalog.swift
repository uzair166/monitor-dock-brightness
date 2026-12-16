import BrightnessCore
import CoreGraphics
import Foundation
import IOKit

/// A screen macOS is showing, with the DDC channels that may reach it.
public struct AttachedDisplay: Sendable {
    public let id: CGDirectDisplayID
    public let name: String
    public let isBuiltIn: Bool
    /// The MST hub on this display's connection, if any.
    public let sidebandBus: (any SidebandBus)?
    /// The display's direct DDC channel, if macOS exposes one.
    public let i2cBus: (any I2CBus)?

    public init(id: CGDirectDisplayID, name: String, isBuiltIn: Bool,
                sidebandBus: (any SidebandBus)?, i2cBus: (any I2CBus)?) {
        self.id = id
        self.name = name
        self.isBuiltIn = isBuiltIn
        self.sidebandBus = sidebandBus
        self.i2cBus = i2cBus
    }
}

public protocol DisplayCatalog: Sendable {
    func displays() -> [AttachedDisplay]
}

/// Reads the online screens from CoreGraphics and pairs them with IORegistry display services by EDID
/// identity (ARCHITECTURE D5).
public struct SystemDisplayCatalog: DisplayCatalog {
    public init() {}

    public func displays() -> [AttachedDisplay] {
        let screens = Self.onlineScreens()
        let framebuffers = Registry.framebuffers()
        let units = DisplayMatching.units(screens: screens.map(\.screen), framebuffers: framebuffers.map(\.framebuffer))
        let api = PrivateIOKit.shared
        let avServices = api.map { api in Registry.services(class: "DCPAVServiceProxy") { IOKitI2CBus(service: $0, api: api) } } ?? [:]
        let dpDevices = api.map { api in Registry.services(class: "DCPDPDeviceProxy") { IOKitSidebandBus(service: $0, api: api) } } ?? [:]
        return screens.map { screen in
            let unit = units[screen.screen.id]
            let name = framebuffers.first { $0.framebuffer.unit == unit }?.name
            return AttachedDisplay(
                id: screen.screen.id,
                name: name ?? (screen.isBuiltIn ? "Built-in Display" : "Display"),
                isBuiltIn: screen.isBuiltIn,
                sidebandBus: unit.flatMap { dpDevices[$0] },
                i2cBus: screen.isBuiltIn ? nil : unit.flatMap { avServices[$0] }
            )
        }
    }

    private static func onlineScreens() -> [(screen: Screen, isBuiltIn: Bool)] {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &ids, &count) == .success else { return [] }
        return ids.prefix(Int(count)).map { id in
            let identity = EDIDIdentity(vendor: CGDisplayVendorNumber(id), product: CGDisplayModelNumber(id),
                                        serial: CGDisplaySerialNumber(id))
            return (Screen(id: id, identity: identity), CGDisplayIsBuiltin(id) != 0)
        }
    }
}

private enum Registry {
    struct NamedFramebuffer {
        let framebuffer: Framebuffer
        let name: String?
    }

    static func framebuffers() -> [NamedFramebuffer] {
        entries(class: "IOMobileFramebufferShim").compactMap { entry, unit in
            defer { IOObjectRelease(entry) }
            guard let attributes = property(entry, "DisplayAttributes") as? [String: Any],
                  let product = attributes["ProductAttributes"] as? [String: Any] else { return nil }
            let number = { (key: String) in (product[key] as? NSNumber)?.uint32Value ?? 0 }
            let identity = EDIDIdentity(vendor: number("LegacyManufacturerID"), product: number("ProductID"),
                                        serial: number("SerialNumber"))
            return NamedFramebuffer(framebuffer: Framebuffer(unit: unit, identity: identity),
                                    name: product["ProductName"] as? String)
        }
    }

    static func services<T>(class name: String, make: (io_service_t) -> T?) -> [String: T] {
        var result: [String: T] = [:]
        for (entry, unit) in entries(class: name) {
            if let value = make(entry) { result[unit] = value }
            IOObjectRelease(entry)
        }
        return result
    }

    /// Entries of `name` with the display unit of their parent ("dispext0@…", "dispext0:dcpav-…").
    /// The caller releases each returned entry.
    private static func entries(class name: String) -> [(io_service_t, String)] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(name), &iterator) == kIOReturnSuccess
        else { return [] }
        defer { IOObjectRelease(iterator) }
        var found: [(io_service_t, String)] = []
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            if let unit = parentUnit(of: entry) {
                found.append((entry, unit))
            } else {
                IOObjectRelease(entry)
            }
        }
        return found
    }

    private static func parentUnit(of entry: io_service_t) -> String? {
        var parent: io_registry_entry_t = 0
        guard IORegistryEntryGetParentEntry(entry, kIOServicePlane, &parent) == kIOReturnSuccess else { return nil }
        defer { IOObjectRelease(parent) }
        var name = [CChar](repeating: 0, count: MemoryLayout<io_name_t>.size)
        guard IORegistryEntryGetName(parent, &name) == kIOReturnSuccess else { return nil }
        let bytes = name.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        return DisplayMatching.unit(fromRegistryName: String(decoding: bytes, as: UTF8.self))
    }

    private static func property(_ entry: io_service_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }
}
