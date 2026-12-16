import Testing
import BrightnessCore

@Suite struct DDCMessageTests {
    @Test func getVCPRequestMatchesTheDDCCIFrame() {
        #expect(DDCMessage.getVCP(.brightness).bytes == [0x51, 0x82, 0x01, 0x10, 0xAC])
    }

    @Test(arguments: [
        (VCPCode.brightness, UInt16(30), [UInt8](arrayLiteral: 0x51, 0x84, 0x03, 0x10, 0x00, 0x1E, 0xB6)),
        (VCPCode.volume, UInt16(0x0102), [0x51, 0x84, 0x03, 0x62, 0x01, 0x02, 0xD9]),
    ])
    func setVCPRequestEncodesValueBigEndian(code: VCPCode, value: UInt16, expected: [UInt8]) {
        #expect(DDCMessage.setVCP(code, value).bytes == expected)
    }

    @Test func everyRequestChecksumMakesTheFrameXorToZeroWithTheDisplayAddress() {
        for raw in UInt8.min...UInt8.max {
            for value in [UInt16(0), 1, 0x7FFF, 0xFFFF] {
                let frames = [DDCMessage.getVCP(VCPCode(raw)), DDCMessage.setVCP(VCPCode(raw), value)]
                for frame in frames {
                    #expect(frame.bytes.reduce(0x6E, ^) == 0)
                }
            }
        }
    }

    @Test(arguments: [
        ([UInt8](arrayLiteral: 0x6E, 0x88, 0x02, 0x00, 0x10, 0x00, 0x00, 0x32, 0x00, 0x12, 0x84), VCPCode.brightness, VCPValue(current: 18, maximum: 50)),
        ([0x6E, 0x88, 0x02, 0x00, 0x12, 0x00, 0x00, 0x32, 0x00, 0x32, 0xA6], VCPCode.contrast, VCPValue(current: 50, maximum: 50)),
    ])
    func decodesRepliesCapturedFromARealMonitor(reply: [UInt8], code: VCPCode, expected: VCPValue) {
        #expect(DDCReply.decode(reply, for: code) == .success(expected))
    }

    @Test func rejectsAReplyWithABadChecksum() {
        let corrupted: [UInt8] = [0x6E, 0x88, 0x02, 0x00, 0x10, 0x00, 0x00, 0x32, 0x00, 0x13, 0x84]
        #expect(DDCReply.decode(corrupted, for: .brightness) == .failure(.badChecksum))
    }

    @Test func reportsAnUnsupportedCodeWhenTheMonitorSaysSo() {
        let reply = Self.reply(result: 0x01, code: 0x62, maximum: 0, current: 0)
        #expect(DDCReply.decode(reply, for: .volume) == .failure(.unsupportedCode))
    }

    @Test func rejectsAReplyForADifferentCode() {
        let reply = Self.reply(result: 0x00, code: 0x12, maximum: 100, current: 5)
        #expect(DDCReply.decode(reply, for: .brightness) == .failure(.wrongCode))
    }

    @Test func treatsTheNullMessageAsBusy() {
        #expect(DDCReply.decode([0x6E, 0x80, 0xBE], for: .brightness) == .failure(.busy))
    }

    @Test(arguments: [[UInt8](), [0x6E], [0x6E, 0x88, 0x02, 0x00, 0x10], [UInt8](repeating: 0, count: 11)])
    func rejectsTruncatedOrEmptyReplies(reply: [UInt8]) {
        #expect(DDCReply.decode(reply, for: .brightness) == .failure(.malformed))
    }

    @Test func ignoresTrailingPaddingAfterTheFrame() {
        let reply = Self.reply(result: 0, code: 0x10, maximum: 100, current: 42) + [0x00, 0x00, 0x00]
        #expect(DDCReply.decode(reply, for: .brightness) == .success(VCPValue(current: 42, maximum: 100)))
    }

    private static func reply(result: UInt8, code: UInt8, maximum: UInt16, current: UInt16) -> [UInt8] {
        var bytes: [UInt8] = [0x6E, 0x88, 0x02, result, code, 0x00,
                              UInt8(maximum >> 8), UInt8(maximum & 0xFF), UInt8(current >> 8), UInt8(current & 0xFF)]
        bytes.append(bytes.reduce(0x50, ^))
        return bytes
    }
}
