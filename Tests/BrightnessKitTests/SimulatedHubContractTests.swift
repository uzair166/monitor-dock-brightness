import Testing
import BrightnessCore
import BrightnessTesting

@Suite struct SimulatedHubContractTests {
    @Test(arguments: SidebandBusContract.checks.map(\.name))
    func simulatedHubHonoursTheSidebandContract(check: String) throws {
        let hub = SimulatedHub(monitors: [
            HubPort(1): SimulatedMonitor(features: [.brightness: VCPValue(current: 18, maximum: 50)]),
        ])
        let contract = SidebandBusContract(bus: hub, monitorPort: HubPort(1))
        let run = try #require(SidebandBusContract.checks.first { $0.name == check }).run
        #expect(try run(contract) == [])
    }
}
