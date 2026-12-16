import Testing
import BrightnessCore
import BrightnessKit
import BrightnessTesting

@MainActor
@Suite struct DisplaysModelTests {
    final class World: Sendable {
        let monitor = SimulatedMonitor(features: [.brightness: VCPValue(current: 18, maximum: 50)])
        let silent = SimulatedMonitor(features: [:])

        @MainActor func model(extraDisplays: [AttachedDisplay] = []) -> DisplaysModel {
            let catalog = FixedCatalog(list: [
                AttachedDisplay(id: 1, name: "Built-in Display", isBuiltIn: true, sidebandBus: nil, i2cBus: nil),
                AttachedDisplay(id: 3, name: "S34C65xV", isBuiltIn: false,
                                sidebandBus: SimulatedHub(monitors: [HubPort(1): monitor]),
                                i2cBus: SimulatedI2C(monitor: monitor, blocked: true)),
            ] + extraDisplays)
            return DisplaysModel(catalog: catalog, pause: NoPause(), clock: InstantClock())
        }
    }

    @Test func showsEveryDisplayWithItsStateAfterRefresh() async {
        let model = World().model()
        await model.refresh()
        #expect(model.rows.map(\.name) == ["S34C65xV", "Built-in Display"])
        #expect(model.rows[0].state == .ready(brightness: 36))
        #expect(model.rows[0].route == .hub(HubPort(1)))
        #expect(model.rows[1].state == .unreachable(.builtIn))
    }

    @Test func movingTheSliderReachesTheMonitorInItsOwnScale() async {
        let world = World()
        let model = world.model()
        await model.refresh()
        model.setBrightness(80, for: 3)
        #expect(model.rows[0].state == .ready(brightness: 80))
        await model.settle()
        #expect(world.monitor.value(of: .brightness)?.current == 40)
    }

    @Test func aDragOnlySendsDistinctMonitorValues() async {
        let world = World()
        let model = world.model()
        await model.refresh()
        for tenth in 360...369 { model.setBrightness(Double(tenth) / 10, for: 3) }
        await model.settle()
        #expect(world.monitor.writes.isEmpty, "36.0–36.9 % all round to the current value 18")
    }

    @Test func aMonitorThatDoesNotAnswerIsExplained() async {
        let world = World()
        let silentDisplay = AttachedDisplay(id: 5, name: "Old Monitor", isBuiltIn: false, sidebandBus: nil,
                                            i2cBus: SimulatedI2C(monitor: world.silent, blocked: true))
        let model = world.model(extraDisplays: [silentDisplay])
        await model.refresh()
        #expect(model.rows.first { $0.id == 5 }?.state == .unreachable(.noAnswer))
    }
}

extension DisplaysModelTests {
    @Test func theRowShowsTheValueTheMonitorWillActuallyHave() async {
        let world = World()
        let model = world.model()
        await model.refresh()
        model.setBrightness(78.6, for: 3)
        await model.settle()
        #expect(world.monitor.value(of: .brightness)?.current == 39)
        #expect(model.rows[0].state == .ready(brightness: 78))
    }
}

@MainActor
@Suite struct DisplayExtrasTests {
    final class World: Sendable {
        let monitor = SimulatedMonitor(features: [
            .brightness: VCPValue(current: 18, maximum: 50), .contrast: VCPValue(current: 50, maximum: 50),
        ])
        let hub: SimulatedHub
        init() { hub = SimulatedHub(monitors: [HubPort(1): monitor]) }

        @MainActor func model() -> DisplaysModel {
            DisplaysModel(catalog: FixedCatalog(list: [
                AttachedDisplay(id: 3, name: "S34C65xV", isBuiltIn: false, sidebandBus: hub, i2cBus: nil),
            ]), pause: NoPause(), clock: InstantClock())
        }
    }

    @Test func extrasAreNotReadUntilAskedFor() async {
        let world = World()
        let model = world.model()
        await model.refresh()
        let requestsForBrightnessOnly = world.hub.requestsSeen
        #expect(model.rows[0].extras == nil)
        await model.loadExtras(for: 3)
        #expect(world.hub.requestsSeen > requestsForBrightnessOnly)
    }

    @Test func onlyFeaturesTheMonitorReportsAreShown() async {
        let world = World()
        let model = world.model()
        await model.refresh()
        await model.loadExtras(for: 3)
        #expect(model.rows[0].extras == [Feature(code: .contrast, percent: 100)])
    }

    @Test func changingContrastReachesTheMonitor() async {
        let world = World()
        let model = world.model()
        await model.refresh()
        await model.loadExtras(for: 3)
        model.set(.contrast, 60, for: 3)
        await model.settle()
        #expect(world.monitor.value(of: .contrast)?.current == 30)
        #expect(model.rows[0].extras == [Feature(code: .contrast, percent: 60)])
    }
}
