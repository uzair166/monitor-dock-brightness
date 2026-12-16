import Testing
import BrightnessCore
import BrightnessKit
import BrightnessTesting

@Suite struct DirectDDCTests {
    static func monitor() -> SimulatedMonitor {
        SimulatedMonitor(features: [.brightness: VCPValue(current: 40, maximum: 100)])
    }

    @Test func readsBrightness() throws {
        let ddc = DirectDDC(bus: SimulatedI2C(monitor: Self.monitor()), pause: NoPause())
        #expect(try ddc.read(.brightness) == VCPValue(current: 40, maximum: 100))
    }

    @Test func writeIsReadBack() throws {
        let ddc = DirectDDC(bus: SimulatedI2C(monitor: Self.monitor()), pause: NoPause())
        try ddc.write(.brightness, 65)
        #expect(try ddc.read(.brightness).current == 65)
    }

    @Test func reportsAnUnsupportedFeatureWithoutRetryingForever() {
        let ddc = DirectDDC(bus: SimulatedI2C(monitor: Self.monitor()), pause: NoPause())
        #expect(throws: TunnelError.ddc(.unsupportedCode)) { try ddc.read(.volume) }
    }

    @Test func failsCleanlyWhenAHubBlocksDDC() {
        let ddc = DirectDDC(bus: SimulatedI2C(monitor: Self.monitor(), blocked: true), pause: NoPause())
        #expect(throws: TunnelError.self) { try ddc.read(.brightness) }
    }
}
