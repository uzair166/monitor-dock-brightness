import Testing
import BrightnessCore

@Suite struct DimmingTests {
    @Test(arguments: [(100.0, 1.0), (40.0, 1.0), (0.0, 1.0)])
    func atOrAboveZeroThePictureIsUntouched(level: Double, factor: Double) {
        #expect(Dimming.pictureFactor(level: level) == factor)
    }

    @Test(arguments: [(-100.0, 0.0), (-50.0, 0.5), (-25.0, 0.75), (-10.0, 0.9), (-130.0, 0.0)])
    func belowZeroThePictureDarkensDownToPureBlack(level: Double, factor: Double) {
        #expect(abs(Dimming.pictureFactor(level: level) - factor) < 0.0001)
    }

    @Test(arguments: [(55.0, 55.0), (0.0, 0.0), (-20.0, 0.0), (-100.0, 0.0)])
    func theBacklightOnlyGetsTheNonNegativePart(level: Double, backlight: Double) {
        #expect(Dimming.backlightPercent(level: level) == backlight)
    }

    @Test(arguments: [(120.0, 100.0), (-170.0, -100.0), (Double.nan, 0.0)])
    func levelsAreClampedToTheRange(level: Double, clamped: Double) {
        #expect(Dimming.clamp(level) == clamped)
    }

    @Test func stepsCrossZeroBothWays() {
        #expect(Dimming.step(from: 0, by: -6.25) == -6.25)
        #expect(Dimming.step(from: -6.25, by: 6.25) == 0)
        #expect(Dimming.step(from: -98, by: -6.25) == -100)
    }

    @Test func aStepUpFromDimmedStopsAtZeroBeforeRaisingTheBacklight() {
        #expect(Dimming.step(from: -3, by: 6.25) == 0)
    }
}
