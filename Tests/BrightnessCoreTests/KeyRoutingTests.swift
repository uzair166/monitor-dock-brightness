import Testing
import BrightnessCore

@Suite struct KeyRoutingTests {
    static func context(pointerOn: UInt32? = 3, controllable: Set<UInt32> = [3, 4], keys: Bool = true,
                        volumeKeys: Bool = true, audioMonitor: UInt32? = 3) -> KeyContext {
        KeyContext(brightnessKeysEnabled: keys, volumeKeysEnabled: volumeKeys, pointerDisplay: pointerOn,
                   controllableDisplays: controllable, audioMonitor: audioMonitor)
    }

    @Test(arguments: [(MediaKey.brightnessUp, 1.0), (.brightnessDown, -1.0)])
    func brightnessKeysAdjustTheDisplayUnderThePointer(key: MediaKey, sign: Double) {
        #expect(KeyRouting.decide(key, modifiers: [], context: Self.context())
            == .adjust(.brightness, percent: sign * KeyRouting.step, displays: [3]))
    }

    @Test func builtInDisplayUnderThePointerIsLeftToMacOS() {
        #expect(KeyRouting.decide(.brightnessUp, modifiers: [], context: Self.context(pointerOn: 1)) == .passThrough)
    }

    @Test func nothingHappensWhenBrightnessKeysAreOff() {
        #expect(KeyRouting.decide(.brightnessUp, modifiers: [], context: Self.context(keys: false)) == .passThrough)
    }

    @Test func optionShiftGivesAQuarterStep() {
        #expect(KeyRouting.decide(.brightnessDown, modifiers: [.option, .shift], context: Self.context())
            == .adjust(.brightness, percent: -KeyRouting.step / 4, displays: [3]))
    }

    @Test func optionAloneIsLeftToMacOSWhichOpensDisplaySettings() {
        #expect(KeyRouting.decide(.brightnessUp, modifiers: [.option], context: Self.context()) == .passThrough)
    }

    @Test func controlAdjustsEveryControllableExternalDisplay() {
        #expect(KeyRouting.decide(.brightnessUp, modifiers: [.control], context: Self.context(pointerOn: 1))
            == .adjust(.brightness, percent: KeyRouting.step, displays: [3, 4]))
    }

    @Test func volumeKeysGoToTheMonitorThatIsPlayingSound() {
        #expect(KeyRouting.decide(.volumeUp, modifiers: [], context: Self.context(pointerOn: 1))
            == .adjust(.volume, percent: KeyRouting.step, displays: [3]))
        #expect(KeyRouting.decide(.mute, modifiers: [], context: Self.context()) == .toggleMute(display: 3))
    }

    @Test func volumeKeysAreLeftToMacOSWhenSoundPlaysElsewhere() {
        #expect(KeyRouting.decide(.volumeUp, modifiers: [], context: Self.context(audioMonitor: nil)) == .passThrough)
        #expect(KeyRouting.decide(.mute, modifiers: [], context: Self.context(volumeKeys: false)) == .passThrough)
    }

    @Test func aMonitorThatCannotBeControlledIsLeftToMacOS() {
        #expect(KeyRouting.decide(.brightnessUp, modifiers: [], context: Self.context(controllable: [4])) == .passThrough)
        #expect(KeyRouting.decide(.volumeUp, modifiers: [], context: Self.context(controllable: [4])) == .passThrough)
    }

    @Test func stepsMatchMacOSSixteenStepBrightness() {
        #expect(KeyRouting.step == 6.25)
    }

    @Test(arguments: [(UInt16(18), 6.25, UInt16(21)), (18, -6.25, 15), (18, 1.5625, 19), (0, -6.25, 0), (100, 6.25, 100)])
    func fractionalStepsMoveWholeUnits(raw: UInt16, percent: Double, expected: UInt16) {
        #expect(VCPScale(maximum: raw == 100 ? 100 : 50).raw(raw, steppedBy: percent) == expected)
    }
}
