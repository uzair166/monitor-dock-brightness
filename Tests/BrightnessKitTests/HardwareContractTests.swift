import Foundation
import os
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

@Suite(.enabled(if: ProcessInfo.processInfo.environment["MDB_HARDWARE"] == "1"), .serialized)
struct HardwareCatalogTests {
    @Test func catalogFindsTheExternalMonitorWithItsHubAndDirectChannel() throws {
        let displays = SystemDisplayCatalog().displays()
        let external = try #require(displays.first { !$0.isBuiltIn }, "\(displays.map(\.name))")
        #expect(!external.name.isEmpty && external.name != "Display")
        #expect(external.sidebandBus != nil)
        #expect(external.i2cBus != nil)
        let builtIn = try #require(displays.first { $0.isBuiltIn })
        #expect(builtIn.sidebandBus == nil && builtIn.i2cBus == nil)
    }

    @Test func directDDCIsBlockedBehindThisDockSoTheTunnelIsNeeded() throws {
        let external = try #require(SystemDisplayCatalog().displays().first { !$0.isBuiltIn })
        let i2c = try #require(external.i2cBus)
        #expect(throws: TunnelError.self) { try DirectDDC(bus: i2c).read(.brightness) }
        let bus = try #require(external.sidebandBus)
        #expect(try SidebandTunnel(bus: bus).read(.brightness, port: HubPort(1)).maximum > 0)
    }
}

extension HardwareCatalogTests {
    @Test func probeChoosesTheHubRouteForTheMonitorBehindTheDock() throws {
        let external = try #require(SystemDisplayCatalog().displays().first { !$0.isBuiltIn })
        let clock = ContinuousClock()
        var result: Result<MonitorLink, Unreachable>?
        let elapsed = clock.measure { result = MonitorLink.probe(external) }
        let link = try #require(try? result?.get())
        #expect(link.route == .hub(HubPort(1)))
        print("probe took \(elapsed)")
    }
}

extension HardwareCatalogTests {
    @Test func aSixtyHertzDragEndsOnItsLastValueQuickly() async throws {
        let external = try #require(SystemDisplayCatalog().displays().first { !$0.isBuiltIn })
        let link = try MonitorLink.probe(external).get()
        let writes = OSAllocatedUnfairLock(initialState: 0)
        let counting = CountingChannel(inner: link, writes: writes)
        let failures = OSAllocatedUnfairLock(initialState: [String]())
        let controller = MonitorController(channel: counting) { code, error in
            failures.withLock { $0.append("\(error)") }
        }
        let original = try await controller.read(.brightness).current
        let clock = ContinuousClock()
        let values = (0...30).map { UInt16(10 + $0) }
        for value in values {
            controller.set(.brightness, value)
            try await Task.sleep(for: .milliseconds(16))
        }
        let lastSet = clock.now
        await controller.settle()
        let tail = clock.now - lastSet
        let final = try await controller.read(.brightness).current
        controller.set(.brightness, original)
        await controller.settle()
        print("drag: \(values.count) values, \(writes.withLock { $0 }) writes, last value applied \(tail) after release, read back \(final), failures \(failures.withLock { $0 })")
        #expect(final == values.last)
        #expect(tail < .milliseconds(250), "one paced gap plus one write")
    }
}

final class CountingChannel: MonitorChannel {
    let inner: any MonitorChannel
    let writes: OSAllocatedUnfairLock<Int>
    init(inner: any MonitorChannel, writes: OSAllocatedUnfairLock<Int>) {
        self.inner = inner
        self.writes = writes
    }
    func read(_ code: VCPCode) throws(TunnelError) -> VCPValue { try inner.read(code) }
    func write(_ code: VCPCode, _ value: UInt16) throws(TunnelError) {
        writes.withLock { $0 += 1 }
        try inner.write(code, value)
    }
}

extension HardwareCatalogTests {
    @Test func systemAudioReportsTheCurrentOutput() throws {
        let output = try #require(SystemAudio.defaultOutput())
        print("default output: \(output.name), display audio: \(output.isDisplayAudio)")
        #expect(!output.name.isEmpty)
    }
}
