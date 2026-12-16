import Testing
import BrightnessCore

@Suite struct DisplayMatchingTests {
    static let samsung = EDIDIdentity(vendor: 19501, product: 29687, serial: 12_345_678)
    static let builtIn = EDIDIdentity(vendor: 1552, product: 41057, serial: 0)

    @Test func matchesEachScreenToTheFramebufferWithTheSameIdentity() {
        let matches = DisplayMatching.units(
            screens: [Screen(id: 1, identity: Self.builtIn), Screen(id: 3, identity: Self.samsung)],
            framebuffers: [Framebuffer(unit: "dispext0", identity: Self.samsung),
                           Framebuffer(unit: "disp0", identity: Self.builtIn)]
        )
        #expect(matches == [1: "disp0", 3: "dispext0"])
    }

    @Test func pairsIdenticalTwinMonitorsInStableOrder() {
        let twin = EDIDIdentity(vendor: 4268, product: 41_234, serial: 0)
        let matches = DisplayMatching.units(
            screens: [Screen(id: 9, identity: twin), Screen(id: 4, identity: twin)],
            framebuffers: [Framebuffer(unit: "dispext1", identity: twin), Framebuffer(unit: "dispext0", identity: twin)]
        )
        #expect(matches == [4: "dispext0", 9: "dispext1"])
    }

    @Test func leavesAScreenUnmatchedRatherThanGuessing() {
        let matches = DisplayMatching.units(
            screens: [Screen(id: 5, identity: Self.samsung)],
            framebuffers: [Framebuffer(unit: "dispext0", identity: Self.builtIn)]
        )
        #expect(matches.isEmpty)
    }

    @Test func neverAssignsOneFramebufferToTwoScreens() {
        let matches = DisplayMatching.units(
            screens: [Screen(id: 2, identity: Self.samsung), Screen(id: 7, identity: Self.samsung)],
            framebuffers: [Framebuffer(unit: "dispext0", identity: Self.samsung)]
        )
        #expect(matches == [2: "dispext0"])
    }

    @Test(arguments: [
        ("dispext0:dcpav-service-epic:0", "dispext0"),
        ("disp0:dcpdp-device-epic:0", "disp0"),
        ("dispext12:dcpav-service-epic:0", "dispext12"),
        ("dispext0@A0000000", "dispext0"),
        ("dcp@2E00000", nil),
        ("", nil),
    ] as [(String, String?)])
    func extractsTheDisplayUnitFromRegistryNames(name: String, unit: String?) {
        #expect(DisplayMatching.unit(fromRegistryName: name) == unit)
    }
}
