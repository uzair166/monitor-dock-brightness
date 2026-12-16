public struct EDIDIdentity: Hashable, Sendable {
    public let vendor: UInt32
    public let product: UInt32
    public let serial: UInt32
    public init(vendor: UInt32, product: UInt32, serial: UInt32) {
        self.vendor = vendor
        self.product = product
        self.serial = serial
    }
}

public struct Screen: Sendable {
    public let id: UInt32
    public let identity: EDIDIdentity
    public init(id: UInt32, identity: EDIDIdentity) {
        self.id = id
        self.identity = identity
    }
}

public struct Framebuffer: Sendable {
    public let unit: String
    public let identity: EDIDIdentity
    public init(unit: String, identity: EDIDIdentity) {
        self.unit = unit
        self.identity = identity
    }
}

/// Pairs macOS screens with the display units ("disp0", "dispext0"…) whose DDC channels belong to them.
public enum DisplayMatching {
    /// Screens and framebuffers with the same EDID identity are paired. Identical twins (same identity) are
    /// paired in a stable order: ascending screen id with ascending unit number. Anything left over stays
    /// unmatched rather than guessed.
    public static func units(screens: [Screen], framebuffers: [Framebuffer]) -> [UInt32: String] {
        let screensByIdentity = Dictionary(grouping: screens, by: \.identity)
        let unitsByIdentity = Dictionary(grouping: framebuffers, by: \.identity)
        var matches: [UInt32: String] = [:]
        for (identity, group) in screensByIdentity {
            let orderedScreens = group.map(\.id).sorted()
            let orderedUnits = (unitsByIdentity[identity] ?? []).map(\.unit).sorted(by: unitOrder)
            for (screen, unit) in zip(orderedScreens, orderedUnits) {
                matches[screen] = unit
            }
        }
        return matches
    }

    /// The display unit a registry entry belongs to: the leading "disp…" token of names such as
    /// "dispext0:dcpav-service-epic:0" or "dispext0@A0000000".
    public static func unit(fromRegistryName name: String) -> String? {
        let token = name.prefix { $0 != ":" && $0 != "@" }
        guard token.hasPrefix("disp"), token.last?.isNumber == true else { return nil }
        return String(token)
    }

    private static func unitOrder(_ lhs: String, _ rhs: String) -> Bool {
        let key = { (unit: String) in (unit.filter(\.isLetter), Int(unit.filter(\.isNumber)) ?? 0) }
        return key(lhs) < key(rhs)
    }
}
