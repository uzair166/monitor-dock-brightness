// DisplayPort 1.2 §2.11 sideband messages. A request or reply is a header (link count, relative address,
// length, start/end flags, sequence bit, CRC-4) followed by a body and its CRC-8. We only address the hub
// we are attached to (link count 1), but replies are parsed for any link count.

public enum SequenceBit: Sendable {
    case zero, one
    public var next: SequenceBit { self == .zero ? .one : .zero }
}

public enum SidebandFrame {
    private static let startOfMessage: UInt8 = 0x80
    private static let endOfMessage: UInt8 = 0x40
    private static let directHubLinkCount: UInt8 = 0x10

    /// A single-chunk request to the directly attached hub. Bodies are built by `SidebandRequest`, which keeps
    /// them within one chunk.
    static func encode(body: [UInt8], sequence: SequenceBit) -> [UInt8] {
        encodeChunk(body: body, sequence: sequence, starts: true, ends: true)
    }

    public static func encodeChunk(body: [UInt8], sequence: SequenceBit, starts: Bool, ends: Bool) -> [UInt8] {
        var header: [UInt8] = [
            directHubLinkCount,
            UInt8(body.count + 1),
            (starts ? startOfMessage : 0) | (ends ? endOfMessage : 0) | (sequence == .one ? 0x10 : 0),
        ]
        header[2] |= headerChecksum(header)
        return header + body + [bodyChecksum(body)]
    }

    /// CRC-4 (polynomial x⁴+x+1) over every header nibble except the last, which holds the result.
    public static func headerChecksum(_ header: [UInt8]) -> UInt8 {
        var remainder: UInt8 = 0
        for nibbleIndex in 0..<(header.count * 2 - 1) {
            let byte = header[nibbleIndex / 2]
            let nibble = nibbleIndex.isMultiple(of: 2) ? byte >> 4 : byte & 0x0F
            for bit in stride(from: 3, through: 0, by: -1) {
                remainder = (remainder << 1) | ((nibble >> UInt8(bit)) & 1)
                if remainder & 0x10 != 0 { remainder ^= 0x13 }
            }
        }
        for _ in 0..<4 {
            remainder <<= 1
            if remainder & 0x10 != 0 { remainder ^= 0x13 }
        }
        return remainder & 0x0F
    }

    /// CRC-8 (polynomial x⁸+x⁷+x⁶+x⁴+x²+1, 0xD5) over the body.
    public static func bodyChecksum(_ body: [UInt8]) -> UInt8 {
        var remainder: UInt16 = 0
        for byte in body {
            for bit in stride(from: 7, through: 0, by: -1) {
                remainder = (remainder << 1) | UInt16((byte >> UInt8(bit)) & 1)
                if remainder & 0x100 != 0 { remainder ^= 0xD5 }
            }
        }
        for _ in 0..<8 {
            remainder <<= 1
            if remainder & 0x100 != 0 { remainder ^= 0xD5 }
        }
        return UInt8(remainder & 0xFF)
    }

    public struct Chunk: Sendable {
        public let body: ArraySlice<UInt8>
        public let starts: Bool
        public let ends: Bool
        public let sequence: SequenceBit
    }

    public static func decodeChunk(_ bytes: [UInt8]) -> Chunk? {
        guard let first = bytes.first else { return nil }
        let headerLength = 1 + Int(first >> 4) / 2 + 2
        guard bytes.count >= headerLength else { return nil }
        let header = Array(bytes[0..<headerLength])
        let flags = header[headerLength - 1]
        guard headerChecksum(header) == flags & 0x0F else { return nil }
        let messageLength = Int(header[headerLength - 2] & 0x3F)
        guard messageLength >= 1, headerLength + messageLength <= bytes.count else { return nil }
        let body = bytes[headerLength..<(headerLength + messageLength - 1)]
        guard bodyChecksum(Array(body)) == bytes[headerLength + messageLength - 1] else { return nil }
        return Chunk(body: body, starts: flags & startOfMessage != 0, ends: flags & endOfMessage != 0,
                     sequence: flags & 0x10 != 0 ? .one : .zero)
    }
}

public enum SidebandError: Error, Equatable, Sendable {
    case corrupt, outOfOrder, rejected, tooLong
}

public enum AssemblyStep: Equatable, Sendable {
    case needMore
    case complete([UInt8])
    case failed(SidebandError)
}

/// Collects the chunks of one reply (the hub delivers them one at a time through the 48-byte DOWN_REP
/// window) and yields the body once the end-of-message chunk arrives.
public struct SidebandReplyAssembler: Sendable {
    private static let maximumBodyLength = 256
    private static let negativeAcknowledgement: UInt8 = 0x80
    private var body: [UInt8]?

    public init() {}

    public mutating func add(_ bytes: [UInt8]) -> AssemblyStep {
        guard let chunk = SidebandFrame.decodeChunk(bytes) else { return .failed(.corrupt) }
        if chunk.starts {
            body = []
        }
        guard var collected = body else { return .failed(.outOfOrder) }
        collected.append(contentsOf: chunk.body)
        guard collected.count <= Self.maximumBodyLength else { return .failed(.tooLong) }
        body = collected
        guard chunk.ends else { return .needMore }
        body = nil
        guard let replyType = collected.first, replyType & Self.negativeAcknowledgement == 0 else {
            return .failed(.rejected)
        }
        return .complete(collected)
    }
}
