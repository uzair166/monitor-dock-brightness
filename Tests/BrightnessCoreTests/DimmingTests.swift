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

extension DimmingTests {
    @Test(arguments: [(100.0, 1.0), (0.0, 1.0 / 3), (-100.0, 0.0), (50.0, 2.0 / 3), (-50.0, 1.0 / 6)])
    func barPositionGivesTheNightZoneTheLeftThird(level: Double, position: Double) {
        #expect(abs(Dimming.barPosition(level: level) - position) < 0.0001)
    }

    @Test func barPositionAndLevelRoundTrip() {
        for tenth in -1000...1000 {
            let level = Double(tenth) / 10
            #expect(abs(Dimming.level(barPosition: Dimming.barPosition(level: level)) - level) < 0.0001)
        }
    }

    @Test func everyStepDownEmptiesTheBarFurther() {
        var level = 100.0
        var position = Dimming.barPosition(level: level)
        for _ in 0..<1000 where level > Dimming.lowest {
            level = Dimming.step(from: level, by: -6.25)
            let next = Dimming.barPosition(level: level)
            #expect(next < position)
            position = next
        }
        #expect(position == 0)
    }
}

extension DimmingTests {
    @Test(arguments: [6.25, 6.25 / 4])
    func everyKeyStepMovesTheBarTheSameDistanceDayOrNight(keyStep: Double) {
        var level = 100.0
        var widths: [Double] = []
        for _ in 0..<1000 where level > Dimming.lowest {
            let next = Dimming.keyStep(from: level, by: -keyStep)
            widths.append(Dimming.barPosition(level: level) - Dimming.barPosition(level: next))
            level = next
        }
        let first = widths.first ?? 0
        #expect(first > 0)
        #expect(widths.allSatisfy { abs($0 - first) < 0.0001 }, "\(widths)")
    }

    @Test func eightPressesTakeTheBacklightMinimumToPureBlack() {
        var level = 0.0
        var presses = 0
        for _ in 0..<100 where level > Dimming.lowest { level = Dimming.keyStep(from: level, by: -6.25); presses += 1 }
        #expect(presses == 8)
    }
}
