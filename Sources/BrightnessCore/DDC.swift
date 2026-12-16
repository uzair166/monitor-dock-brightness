public struct VCPCode: Hashable, Sendable {
    public let rawValue: UInt8
    public init(_ rawValue: UInt8) { self.rawValue = rawValue }

    public static let brightness = VCPCode(0x10)
    public static let contrast = VCPCode(0x12)
    public static let input = VCPCode(0x60)
    public static let volume = VCPCode(0x62)
    public static let mute = VCPCode(0x8D)
}

public struct VCPValue: Equatable, Sendable {
    public let current: UInt16
    public let maximum: UInt16
    public init(current: UInt16, maximum: UInt16) {
        self.current = current
        self.maximum = maximum
    }
}

/// A DDC/CI request as sent on the wire, starting at the host source address (0x51) and ending with
/// the checksum. Transports that take the 0x51 sub-address separately send `bytes.dropFirst()`.
public struct DDCMessage: Equatable, Sendable {
    public let bytes: [UInt8]

    public static func getVCP(_ code: VCPCode) -> DDCMessage {
        DDCMessage(payload: [0x01, code.rawValue])
    }

    public static func setVCP(_ code: VCPCode, _ value: UInt16) -> DDCMessage {
        DDCMessage(payload: [0x03, code.rawValue, UInt8(value >> 8), UInt8(value & 0xFF)])
    }

    private init(payload: [UInt8]) {
        var frame: [UInt8] = [DDCAddress.hostSource, 0x80 | UInt8(payload.count)] + payload
        frame.append(frame.reduce(DDCAddress.displayWrite, ^))
        bytes = frame
    }
}

enum DDCAddress {
    static let hostSource: UInt8 = 0x51
    static let displayWrite: UInt8 = 0x6E
    static let hostVirtual: UInt8 = 0x50
}

public enum DDCReplyError: Error, Equatable, Sendable {
    case malformed, badChecksum, busy, unsupportedCode, wrongCode
}

public enum DDCReply {
    private static let nullMessage: [UInt8] = [DDCAddress.displayWrite, 0x80]
    private static let vcpReplyLength = 11
    private static let vcpReplyOpcode: UInt8 = 0x02

    /// Decodes a "VCP feature reply" (DDC/CI 1.1 §4.4). Bytes after the frame are read padding and ignored.
    public static func decode(_ bytes: [UInt8], for code: VCPCode) -> Result<VCPValue, DDCReplyError> {
        guard bytes.first == DDCAddress.displayWrite else { return .failure(.malformed) }
        if bytes.starts(with: nullMessage) { return .failure(.busy) }
        guard bytes.count >= vcpReplyLength, bytes[1] == 0x88, bytes[2] == vcpReplyOpcode else {
            return .failure(.malformed)
        }
        let frame = bytes.prefix(vcpReplyLength)
        guard frame.reduce(DDCAddress.hostVirtual, ^) == 0 else { return .failure(.badChecksum) }
        guard frame[3] == 0 else { return .failure(.unsupportedCode) }
        guard frame[4] == code.rawValue else { return .failure(.wrongCode) }
        return .success(VCPValue(
            current: UInt16(frame[8]) << 8 | UInt16(frame[9]),
            maximum: UInt16(frame[6]) << 8 | UInt16(frame[7])
        ))
    }
}
