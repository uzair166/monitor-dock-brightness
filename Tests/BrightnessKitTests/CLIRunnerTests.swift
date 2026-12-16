import Testing
import BrightnessCore
import BrightnessKit
import BrightnessTesting
import os

struct FixedCatalog: DisplayCatalog {
    let list: [AttachedDisplay]
    func displays() -> [AttachedDisplay] { list }
}

@Suite struct CLIRunnerTests {
    final class World: Sendable {
        let monitor = SimulatedMonitor(features: [
            .brightness: VCPValue(current: 18, maximum: 50), .contrast: VCPValue(current: 50, maximum: 50),
        ])
        let output = OSAllocatedUnfairLock(initialState: [String]())
        var text: String { output.withLock { $0.joined(separator: "\n") } }

        func runner() -> CLIRunner {
            let hub = SimulatedHub(monitors: [HubPort(1): monitor])
            let catalog = FixedCatalog(list: [
                AttachedDisplay(id: 1, name: "Built-in Display", isBuiltIn: true, sidebandBus: nil, i2cBus: nil),
                AttachedDisplay(id: 3, name: "S34C65xV", isBuiltIn: false, sidebandBus: hub,
                                i2cBus: SimulatedI2C(monitor: monitor, blocked: true)),
            ])
            return CLIRunner(catalog: catalog, pause: NoPause(), version: "1.0.0") { line in
                self.output.withLock { $0.append(line) }
            }
        }
    }

    @Test func listShowsEachDisplayWithItsRouteAndBrightness() {
        let world = World()
        #expect(world.runner().run(["list"]) == .ok)
        #expect(world.text == """
        1  Built-in Display — built-in display, controlled by macOS
        2  S34C65xV — through dock (hub port 1) · brightness 36%
        """)
    }

    @Test func setInPercentWritesTheMonitorsOwnScale() {
        let world = World()
        #expect(world.runner().run(["set", "brightness", "80"]) == .ok)
        #expect(world.monitor.value(of: .brightness)?.current == 40)
        #expect(world.text == "S34C65xV: 80%")
    }

    @Test func relativeChangeIsInPercentPoints() {
        let world = World()
        #expect(world.runner().run(["set", "brightness", "+10"]) == .ok)
        #expect(world.monitor.value(of: .brightness)?.current == 23)
    }

    @Test func rawModeUsesTheMonitorsScale() {
        let world = World()
        #expect(world.runner().run(["set", "brightness", "-3", "--raw"]) == .ok)
        #expect(world.monitor.value(of: .brightness)?.current == 15)
        #expect(world.text == "S34C65xV: 15/50")
    }

    @Test func getPrintsPercent() {
        let world = World()
        #expect(world.runner().run(["get", "contrast"]) == .ok)
        #expect(world.text == "S34C65xV: 100%")
    }

    @Test func unsupportedSettingIsExplainedAndFails() {
        let world = World()
        #expect(world.runner().run(["get", "volume"]) == .failure)
        #expect(world.text == "S34C65xV: this monitor doesn't support that setting")
    }

    @Test func selectingTheBuiltInDisplayExplainsThereIsNothingToControl() {
        let world = World()
        #expect(world.runner().run(["get", "brightness", "--display", "1"]) == .failure)
        #expect(world.text.contains("No controllable display matches “1”"))
    }

    @Test func usageErrorsExitWithCodeTwoAndExplain() {
        let world = World()
        #expect(world.runner().run(["set", "brightness"]) == .usage)
        #expect(world.text.hasPrefix("error: say the value"))
    }

    @Test func doctorReportsRouteAndFeatures() {
        let world = World()
        #expect(world.runner().run(["doctor"]) == .ok)
        #expect(world.text.contains("route: through dock (hub port 1)"))
        #expect(world.text.contains("brightness: 18/50"))
        #expect(world.text.contains("volume: unsupported"))
    }
}
