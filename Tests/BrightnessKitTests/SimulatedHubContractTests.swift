import Testing
import BrightnessCore
import BrightnessKit
import BrightnessTesting

@Suite struct SimulatedHubContractTests {
    static func hub() -> SimulatedHub {
        SimulatedHub(monitors: [
            HubPort(1): SimulatedMonitor(features: [.brightness: VCPValue(current: 18, maximum: 50)]),
        ])
    }

    @Test(arguments: SidebandBusContract.checks.map(\.name))
    func simulatedHubHonoursTheSidebandContract(check: String) throws {
        let run = try #require(SidebandBusContract.checks.first { $0.name == check }).run
        let failures = try run(SidebandBusContract(bus: Self.hub(), monitorPort: HubPort(1)))
        #expect(failures.isEmpty, "\(failures)")
    }

    @Test(arguments: SidebandBusContract.checks.map(\.name).filter { $0.hasPrefix("tunnel") })
    func tunnelWorksWhenMacOSClearsTheReadyFlagFirst(check: String) throws {
        let hub = Self.hub()
        hub.loseReadyFlags()
        let run = try #require(SidebandBusContract.checks.first { $0.name == check }).run
        let failures = try run(SidebandBusContract(bus: hub, monitorPort: HubPort(1)))
        #expect(failures.isEmpty, "\(failures)")
    }
}
