public struct HubPort: Hashable, Sendable {
    public let number: UInt8
    public init(_ number: UInt8) { self.number = number & 0x0F }
}

/// LINK_ADDRESS (DisplayPort 1.2 §2.11.9.1): asks the hub which ports it has and what is attached.
public enum LinkAddress {
    static let requestIdentifier: UInt8 = 0x01
    static let requestBody: [UInt8] = [requestIdentifier]

    private enum PeerDevice: UInt8 {
        case none = 0, upstream = 1, branch = 2, sink = 3, legacyConverter = 4
    }

    private static let guidLength = 16
    private static let inputPortFlag: UInt8 = 0x80
    private static let displayPlugged: UInt8 = 0x40

    /// Output ports with a monitor plugged in, in port order. A reply that is truncated or malformed yields
    /// the ports read before the damage (never a guess about the rest).
    public static func sinkPorts(in reply: [UInt8]) -> [HubPort] {
        var reader = ByteReader(reply)
        guard reader.read() == requestIdentifier, reader.skip(guidLength), let portCount = reader.read() else {
            return []
        }
        var sinks: [HubPort] = []
        for _ in 0..<(portCount & 0x0F) {
            guard let descriptor = reader.read(), let status = reader.read() else { break }
            if descriptor & inputPortFlag != 0 { continue }
            guard reader.skip(1 + guidLength + 1) else { break }
            let peer = PeerDevice(rawValue: (descriptor >> 4) & 0x07)
            if status & displayPlugged != 0, peer == .sink || peer == .legacyConverter {
                sinks.append(HubPort(descriptor))
            }
        }
        return sinks
    }
}

struct ByteReader {
    private let bytes: [UInt8]
    private var offset = 0

    init(_ bytes: [UInt8]) { self.bytes = bytes }

    mutating func read() -> UInt8? {
        guard offset < bytes.count else { return nil }
        defer { offset += 1 }
        return bytes[offset]
    }

    mutating func read(_ count: Int) -> ArraySlice<UInt8>? {
        guard count >= 0, offset + count <= bytes.count else { return nil }
        defer { offset += count }
        return bytes[offset..<(offset + count)]
    }

    mutating func skip(_ count: Int) -> Bool { read(count) != nil }
}
