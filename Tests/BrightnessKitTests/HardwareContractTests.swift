import Foundation
import Testing
import BrightnessCore
import BrightnessKit
import BrightnessTesting

/// Runs the sideband contract against a real dock. Opt in with MDB_HARDWARE=1 (it briefly changes the
/// monitor's brightness by one step and restores it).
@Suite(.enabled(if: ProcessInfo.processInfo.environment["MDB_HARDWARE"] == "1"), .serialized)
struct HardwareContractTests {
    @Test(arguments: SidebandBusContract.checks.map(\.name))
    func realHubHonoursTheSidebandContract(check: String) throws {
        let bus = try #require(SidebandBuses.discover().first, "no MST-capable dock attached")
        let contract = SidebandBusContract(bus: bus, monitorPort: HubPort(1))
        let run = try #require(SidebandBusContract.checks.first { $0.name == check }).run
        let failures = try run(contract)
        #expect(failures.isEmpty, "\(failures)")
    }
}
