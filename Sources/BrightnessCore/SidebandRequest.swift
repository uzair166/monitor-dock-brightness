/// The only sideband requests this app sends. Each is built from validated parts and fits one 48-byte
/// DOWN_REQ chunk, so no caller can produce an oversized or malformed request.
public struct SidebandRequest: Sendable {
    public static let maximumFrameLength = 48

    private enum Kind: UInt8 {
        case linkAddress = 0x01
        case remoteI2CRead = 0x22
        case remoteI2CWrite = 0x23
    }

    private static let ddcAddress: UInt8 = 0x37
    private static let vcpReplyLength: UInt8 = 11
    /// DDC/CI needs ≥40 ms between a request and reading its reply. The hub waits this many 10 ms units
    /// between the two I2C transactions (measured working at 4 on a Synaptics hub).
    private static let ddcReplyDelay: UInt8 = 4

    private let kind: Kind
    private let port: HubPort?
    let body: [UInt8]

    public static let linkAddress = SidebandRequest(kind: .linkAddress, port: nil, body: LinkAddress.requestBody)

    public static func readVCP(_ code: VCPCode, port: HubPort) -> SidebandRequest {
        let message = DDCMessage.getVCP(code).bytes
        let oneWriteTransaction: UInt8 = 1
        let body = [Kind.remoteI2CRead.rawValue, port.number << 4 | oneWriteTransaction,
                    ddcAddress, UInt8(message.count)] + message
            + [ddcReplyDelay, ddcAddress, vcpReplyLength]
        return SidebandRequest(kind: .remoteI2CRead, port: port, body: body)
    }

    public static func writeVCP(_ code: VCPCode, _ value: UInt16, port: HubPort) -> SidebandRequest {
        let message = DDCMessage.setVCP(code, value).bytes
        let body = [Kind.remoteI2CWrite.rawValue, port.number << 4, ddcAddress, UInt8(message.count)] + message
        return SidebandRequest(kind: .remoteI2CWrite, port: port, body: body)
    }

    public func frame(sequence: SequenceBit) -> [UInt8] {
        SidebandFrame.encode(body: body, sequence: sequence)
    }

    /// The bytes the monitor returned, from a REMOTE_I2C_READ reply: `[0x22, port, count, data…]`.
    public func i2cData(from reply: [UInt8]) -> [UInt8]? {
        var reader = ByteReader(reply)
        guard kind == .remoteI2CRead, isFromThisRequest(&reader), let count = reader.read(),
              let data = reader.read(Int(count)) else { return nil }
        return Array(data)
    }

    public func isAcknowledged(by reply: [UInt8]) -> Bool {
        var reader = ByteReader(reply)
        return isFromThisRequest(&reader)
    }

    func answers(replyType: UInt8?) -> Bool {
        replyType.map { $0 & 0x7F == kind.rawValue } ?? false
    }

    private func isFromThisRequest(_ reader: inout ByteReader) -> Bool {
        guard reader.read() == kind.rawValue else { return false }
        guard let port else { return true }
        return reader.read().map(HubPort.init) == port
    }
}
