import Testing
@testable import BrightnessCore

@Suite struct SidebandFramingTests {
    @Test func encodesTheLinkAddressRequestExactlyAsTheHubAcceptedIt() {
        #expect(SidebandFrame.encode(body: [0x01], sequence: .zero) == [0x10, 0x02, 0xCB, 0x01, 0xD5])
    }

    @Test(arguments: [
        [UInt8](arrayLiteral: 0x10, 0x2D, 0x8C), [0x10, 0x25, 0x56], [0x10, 0x0F, 0xC7], [0x10, 0x03, 0xCE], [0x10, 0x0F, 0xD4],
    ])
    func headerChecksumMatchesHeadersCapturedFromARealHub(header: [UInt8]) {
        #expect(SidebandFrame.headerChecksum(header) == header[2] & 0x0F)
    }

    static let capturedBodies: [([UInt8], UInt8)] = [
        ([0x01], 0xD5),
        ([0x23, 0x01], 0x7D),
        ([0x22, 0x01, 0x0B, 0x6E, 0x88, 0x02, 0x00, 0x10, 0x00, 0x00, 0x32, 0x00, 0x12, 0x84], 0x65),
    ]

    @Test(arguments: capturedBodies)
    func bodyChecksumMatchesBodiesCapturedFromARealHub(body: [UInt8], crc: UInt8) {
        #expect(SidebandFrame.bodyChecksum(body) == crc)
    }

    @Test func sequenceNumberIsCarriedInTheHeaderAndCovered() {
        let zero = SidebandFrame.encode(body: [0x01], sequence: .zero)
        let one = SidebandFrame.encode(body: [0x01], sequence: .one)
        #expect(zero[2] & 0x10 == 0)
        #expect(one[2] & 0x10 == 0x10)
        #expect(SidebandFrame.headerChecksum(Array(one.prefix(3))) == one[2] & 0x0F)
    }

    @Test func decodesASingleChunkReply() {
        let chunk = Self.pad([0x10, 0x03, 0xCE, 0x23, 0x01, 0x7D])
        var assembler = SidebandReplyAssembler()
        #expect(assembler.add(chunk) == .complete([0x23, 0x01]))
    }

    @Test func reassemblesAReplySplitAcrossChunks() {
        let body = (0..<60).map { UInt8($0) }
        let chunks = Self.replyChunks(body: body, split: 40)
        var assembler = SidebandReplyAssembler()
        #expect(assembler.add(chunks[0]) == .needMore)
        #expect(assembler.add(chunks[1]) == .complete(body))
    }

    @Test func rejectsAChunkWhoseHeaderChecksumIsWrong() {
        var chunk = Self.pad([0x10, 0x03, 0xCE, 0x23, 0x01, 0x7D])
        chunk[2] ^= 0x01
        var assembler = SidebandReplyAssembler()
        #expect(assembler.add(chunk) == .failed(.corrupt))
    }

    @Test func rejectsAChunkWhoseBodyChecksumIsWrong() {
        let chunk = Self.pad([0x10, 0x03, 0xCE, 0x23, 0x01, 0x7E])
        var assembler = SidebandReplyAssembler()
        #expect(assembler.add(chunk) == .failed(.corrupt))
    }

    @Test func rejectsAContinuationWithoutAStart() {
        let chunks = Self.replyChunks(body: Array(repeating: 7, count: 60), split: 40)
        var assembler = SidebandReplyAssembler()
        #expect(assembler.add(chunks[1]) == .failed(.outOfOrder))
    }

    @Test func reportsANegativeAcknowledgement() {
        let body: [UInt8] = [0x80 | 0x22, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0x04, 0x00]
        var assembler = SidebandReplyAssembler()
        #expect(assembler.add(Self.replyChunks(body: body, split: 48)[0]) == .failed(.rejected))
    }

    @Test func roundTripsEveryBodyLengthThatFitsOneChunk() {
        for length in 1...44 {
            let body = (0..<length).map { UInt8(truncatingIfNeeded: $0 &* 37) }
            var assembler = SidebandReplyAssembler()
            #expect(assembler.add(Self.pad(SidebandFrame.encode(body: body, sequence: .one))) == .complete(body))
        }
    }

    static func pad(_ bytes: [UInt8]) -> [UInt8] { bytes + Array(repeating: 0, count: 48 - bytes.count) }

    static func replyChunks(body: [UInt8], split: Int) -> [[UInt8]] {
        let parts = stride(from: 0, to: body.count, by: split).map { Array(body[$0..<min($0 + split, body.count)]) }
        return parts.enumerated().map { index, part in
            var header: [UInt8] = [0x10, UInt8(part.count + 1),
                                   (index == 0 ? 0x80 : 0) | (index == parts.count - 1 ? 0x40 : 0)]
            header[2] |= SidebandFrame.headerChecksum(header)
            return pad(header + part + [SidebandFrame.bodyChecksum(part)])
        }
    }
}
