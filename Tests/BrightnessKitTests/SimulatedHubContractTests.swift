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

extension SimulatedHubContractTests {
    @Test func twoTunnelsOnOneHubNeverInterleaveExchanges() async throws {
        let monitor = SimulatedMonitor(features: [.brightness: VCPValue(current: 18, maximum: 50)])
        let hub = SimulatedHub(monitors: [HubPort(1): monitor])
        hub.replyAfter(polls: 6)
        let failures = await withTaskGroup(of: Int.self) { group in
            for _ in 0..<2 {
                group.addTask {
                    let tunnel = SidebandTunnel(bus: hub, pause: ThreadPause())
                    var failed = 0
                    for _ in 0..<200 where (try? tunnel.read(.brightness, port: HubPort(1))) == nil { failed += 1 }
                    return failed
                }
            }
            return await group.reduce(0, +)
        }
        #expect(failures == 0)
    }
}

extension SimulatedHubContractTests {
    @Test func concurrentReadsOfDifferentFeaturesNeverSwapValues() async {
        let monitor = SimulatedMonitor(features: [.brightness: VCPValue(current: 18, maximum: 50),
                                                  .contrast: VCPValue(current: 44, maximum: 50)])
        let hub = SimulatedHub(monitors: [HubPort(1): monitor])
        hub.replyAfter(polls: 6)
        let clock = ContinuousClock()
        let start = clock.now
        let wrong = await withTaskGroup(of: Int.self) { group in
            for (code, expected) in [(VCPCode.brightness, UInt16(18)), (.contrast, 44)] {
                group.addTask {
                    let tunnel = SidebandTunnel(bus: hub, pause: ThreadPause())
                    var wrong = 0
                    for _ in 0..<100 {
                        if let value = try? tunnel.read(code, port: HubPort(1)), value.current != expected { wrong += 1 }
                    }
                    return wrong
                }
            }
            return await group.reduce(0, +)
        }
        print("200 concurrent reads took \(clock.now - start)")
        #expect(wrong == 0)
    }
}
