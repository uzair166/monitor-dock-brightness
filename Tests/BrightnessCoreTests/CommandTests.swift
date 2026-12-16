import Testing
import BrightnessCore

@Suite struct CommandTests {
    @Test(arguments: [
        (["list"], Command.list),
        ([], .list),
        (["get", "brightness"], .get(.brightness, display: nil, raw: false)),
        (["get", "volume", "--display", "2"], .get(.volume, display: "2", raw: false)),
        (["set", "brightness", "40"], .set(.brightness, .absolute(40), display: nil, raw: false)),
        (["set", "contrast", "+5"], .set(.contrast, .relative(5), display: nil, raw: false)),
        (["set", "brightness", "-10", "--raw"], .set(.brightness, .relative(-10), display: nil, raw: true)),
        (["set", "0x14", "5", "--display", "S34"], .set(VCPCode(0x14), .absolute(5), display: "S34", raw: false)),
        (["doctor"], .doctor),
        (["--version"], .version),
        (["help"], .help),
        (["-h"], .help),
    ] as [([String], Command)])
    func parsesValidCommands(arguments: [String], command: Command) {
        #expect(Command.parse(arguments) == .success(command))
    }

    @Test(arguments: [
        (["get"], UsageError.missingFeature),
        (["get", "sparkle"], .unknownFeature("sparkle")),
        (["set", "brightness"], .missingValue),
        (["set", "brightness", "bright"], .invalidValue("bright")),
        (["set", "brightness", "70000"], .invalidValue("70000")),
        (["get", "brightness", "--display"], .missingDisplay),
        (["frobnicate"], .unknownCommand("frobnicate")),
        (["get", "brightness", "--loud"], .unknownOption("--loud")),
    ] as [([String], UsageError)])
    func rejectsInvalidCommandsWithAReason(arguments: [String], error: UsageError) {
        #expect(Command.parse(arguments) == .failure(error))
    }

    @Test(arguments: [
        (UInt16(50), UInt16(0), UInt16(0)), (50, 100, 50), (50, 36, 18), (50, 37, 19), (100, 40, 40), (1, 50, 1),
    ])
    func mapsPercentToTheMonitorsScale(maximum: UInt16, percent: UInt16, raw: UInt16) {
        #expect(VCPScale(maximum: maximum).raw(fromPercent: percent) == raw)
    }

    @Test func percentRoundTripsForEveryRawValue() {
        for maximum in UInt16(1)...100 {
            let scale = VCPScale(maximum: maximum)
            for raw in 0...maximum {
                #expect(scale.raw(fromPercent: scale.percent(fromRaw: raw)) == raw)
            }
        }
    }

    @Test func clampsOutOfRangeRequests() {
        let scale = VCPScale(maximum: 50)
        #expect(scale.raw(fromPercent: 250) == 50)
        #expect(scale.clamp(raw: -4) == 0)
        #expect(scale.clamp(raw: 99) == 50)
    }
}

extension CommandTests {
    @Test func steppingUpThenDownReturnsToTheStartingValue() {
        for maximum in [UInt16(10), 50, 100, 255] {
            let scale = VCPScale(maximum: maximum)
            for raw in UInt16(0)...maximum {
                for delta in [1, 3, 5, 6, 10, 25] {
                    let up = scale.raw(raw, steppedBy: delta)
                    guard up < maximum else { continue }
                    #expect(scale.raw(up, steppedBy: -delta) == raw, "max \(maximum) raw \(raw) delta \(delta)")
                }
            }
        }
    }

    @Test func everyNonZeroStepMovesAtLeastOneUnit() {
        let scale = VCPScale(maximum: 50)
        #expect(scale.raw(18, steppedBy: 1) == 19)
        #expect(scale.raw(18, steppedBy: -1) == 17)
        #expect(scale.raw(0, steppedBy: -5) == 0)
        #expect(scale.raw(50, steppedBy: 5) == 50)
    }
}

extension CommandTests {
    @Test(arguments: [(36.0, UInt16(18)), (36.9, 18), (37.0, 19), (0.4, 0), (99.9, 50), (150, 50), (-3, 0)])
    func mapsSliderPercentagesToTheNearestUnit(percent: Double, raw: UInt16) {
        #expect(VCPScale(maximum: 50).raw(fromSlider: percent) == raw)
    }
}
