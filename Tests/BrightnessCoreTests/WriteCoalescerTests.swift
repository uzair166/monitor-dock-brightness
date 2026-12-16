import Testing
import BrightnessCore

@Suite struct WriteCoalescerTests {
    @Test func sendsImmediatelyWhenIdle() {
        var coalescer = WriteCoalescer()
        #expect(coalescer.submit(.brightness, 10) == .send(.brightness, 10))
    }

    @Test func keepsOnlyTheLatestValueWhileAWriteIsInFlight() {
        var coalescer = WriteCoalescer()
        _ = coalescer.submit(.brightness, 10)
        for value in UInt16(11)...UInt16(70) {
            #expect(coalescer.submit(.brightness, value) == .wait)
        }
        #expect(coalescer.finished() == .send(.brightness, 70))
        #expect(coalescer.finished() == .idle)
    }

    @Test func keepsTheLatestValueForEachFeatureInFirstSubmittedOrder() {
        var coalescer = WriteCoalescer()
        _ = coalescer.submit(.brightness, 1)
        _ = coalescer.submit(.volume, 5)
        _ = coalescer.submit(.brightness, 2)
        _ = coalescer.submit(.volume, 6)
        #expect(coalescer.finished() == .send(.volume, 6))
        #expect(coalescer.finished() == .send(.brightness, 2))
        #expect(coalescer.finished() == .idle)
    }

    @Test func skipsAValueEqualToTheOneAlreadyBeingWritten() {
        var coalescer = WriteCoalescer()
        _ = coalescer.submit(.brightness, 10)
        _ = coalescer.submit(.brightness, 11)
        _ = coalescer.submit(.brightness, 10)
        #expect(coalescer.finished() == .idle)
    }

    @Test func neverSendsTwoWritesAtOnceUnderAnyInterleaving() {
        var generator = SystemRandomNumberGenerator()
        for _ in 0..<500 {
            var coalescer = WriteCoalescer()
            var inFlight = 0
            var lastSubmitted: [VCPCode: UInt16] = [:]
            var lastSent: [VCPCode: UInt16] = [:]
            for _ in 0..<40 {
                let action: WriteCoalescer.Action
                if inFlight > 0 && Bool.random(using: &generator) {
                    inFlight -= 1
                    action = coalescer.finished()
                } else {
                    let code = Bool.random(using: &generator) ? VCPCode.brightness : .contrast
                    let value = UInt16.random(in: 0...100, using: &generator)
                    lastSubmitted[code] = value
                    action = coalescer.submit(code, value)
                }
                if case .send(let code, let value) = action {
                    inFlight += 1
                    lastSent[code] = value
                }
                #expect(inFlight <= 1)
            }
            while inFlight > 0 {
                inFlight -= 1
                if case .send(let code, let value) = coalescer.finished() {
                    inFlight += 1
                    lastSent[code] = value
                }
            }
            #expect(lastSent == lastSubmitted, "the monitor must end at the last value asked for")
        }
    }
}
