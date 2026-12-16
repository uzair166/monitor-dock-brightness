import Testing
import BrightnessCore

@Suite struct AudioRoutingTests {
    static let displays: [(id: UInt32, name: String)] = [(3, "S34C65xV"), (4, "DELL U2723QE")]

    @Test func picksTheDisplayWhoseNameMatchesTheDisplayAudioOutput() {
        #expect(AudioRouting.monitor(output: AudioOutput(name: "S34C65xV", isDisplayAudio: true), displays: Self.displays) == 3)
    }

    @Test func ignoresOutputsThatAreNotDisplayAudio() {
        #expect(AudioRouting.monitor(output: AudioOutput(name: "S34C65xV", isDisplayAudio: false), displays: Self.displays) == nil)
        #expect(AudioRouting.monitor(output: nil, displays: Self.displays) == nil)
    }

    @Test func fallsBackToTheOnlyControllableMonitorWhenNamesDiffer() {
        let output = AudioOutput(name: "Samsung Display Audio", isDisplayAudio: true)
        #expect(AudioRouting.monitor(output: output, displays: [(3, "S34C65xV")]) == 3)
        #expect(AudioRouting.monitor(output: output, displays: Self.displays) == nil, "ambiguous: don't guess")
    }

    @Test func matchesNamesIgnoringCaseAndSpacing() {
        let output = AudioOutput(name: " dell u2723qe ", isDisplayAudio: true)
        #expect(AudioRouting.monitor(output: output, displays: Self.displays) == 4)
    }

    @Test(arguments: [(UInt16(1), UInt16(2)), (2, 1), (0, 1)])
    func muteTogglesBetweenTheStandardValues(current: UInt16, next: UInt16) {
        #expect(AudioRouting.toggledMute(current) == next)
    }
}
