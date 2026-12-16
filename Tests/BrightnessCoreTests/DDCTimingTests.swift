import Testing
import BrightnessCore

@Suite struct DDCTimingTests {
    @Test(arguments: [
        (Duration.zero, Duration.milliseconds(100)),
        (.milliseconds(30), .milliseconds(70)),
        (.milliseconds(100), .zero),
        (.seconds(3), .zero),
    ])
    func waitsOutTheRestOfTheMinimumGap(elapsed: Duration, wait: Duration) {
        #expect(DDCTiming.wait(sinceLastMessage: elapsed) == wait)
    }

    @Test func noWaitBeforeTheFirstMessage() {
        #expect(DDCTiming.wait(sinceLastMessage: nil) == .zero)
    }
}
