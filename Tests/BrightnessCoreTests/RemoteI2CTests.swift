import Testing
@testable import BrightnessCore

@Suite struct RemoteI2CTests {
    @Test func readRequestMatchesTheBodyARealHubAnswered() {
        let request = SidebandRequest.readVCP(.brightness, port: HubPort(1))
        #expect(request.body == [0x22, 0x11, 0x37, 0x05, 0x51, 0x82, 0x01, 0x10, 0xAC, 0x04, 0x37, 0x0B])
    }

    @Test func writeRequestMatchesTheBodyARealHubAnswered() {
        let request = SidebandRequest.writeVCP(.brightness, 30, port: HubPort(1))
        #expect(request.body == [0x23, 0x10, 0x37, 0x07, 0x51, 0x84, 0x03, 0x10, 0x00, 0x1E, 0xB6])
    }

    @Test func linkAddressRequestFramesAsTheHubAcceptedIt() {
        #expect(SidebandRequest.linkAddress.frame(sequence: .zero) == [0x10, 0x02, 0xCB, 0x01, 0xD5])
    }

    @Test func everyRequestFitsOneDownRequestChunk() {
        for port in UInt8(0)...15 {
            for code in UInt8.min...UInt8.max {
                for request in [SidebandRequest.readVCP(VCPCode(code), port: HubPort(port)),
                                .writeVCP(VCPCode(code), .max, port: HubPort(port)), .linkAddress] {
                    #expect(request.frame(sequence: .one).count <= SidebandRequest.maximumFrameLength)
                }
            }
        }
    }

    @Test func extractsTheMonitorsBytesFromAReadReplyCapturedFromARealHub() {
        let reply: [UInt8] = [0x22, 0x01, 0x0B, 0x6E, 0x88, 0x02, 0x00, 0x10, 0x00, 0x00, 0x32, 0x00, 0x12, 0x84]
        #expect(SidebandRequest.readVCP(.brightness, port: HubPort(1)).i2cData(from: reply)
            == [0x6E, 0x88, 0x02, 0x00, 0x10, 0x00, 0x00, 0x32, 0x00, 0x12, 0x84])
    }

    @Test(arguments: [
        [UInt8](arrayLiteral: 0x22, 0x02, 0x01, 0x6E),
        [0x23, 0x01, 0x01, 0x6E],
        [0x22, 0x01, 0x05, 0x6E],
        [0x22],
        [],
    ])
    func rejectsReadRepliesForAnotherPortRequestOrLength(reply: [UInt8]) {
        #expect(SidebandRequest.readVCP(.brightness, port: HubPort(1)).i2cData(from: reply) == nil)
    }

    @Test func acceptsTheWriteAcknowledgementForItsPort() {
        let request = SidebandRequest.writeVCP(.brightness, 30, port: HubPort(1))
        #expect(request.isAcknowledged(by: [0x23, 0x01]))
        #expect(!request.isAcknowledged(by: [0x23, 0x02]))
        #expect(!request.isAcknowledged(by: [0x22, 0x01]))
    }
}
