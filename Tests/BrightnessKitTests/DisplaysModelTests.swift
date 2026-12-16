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

extension DisplaysModelTests {
    @Test func aKeyStepMovesTheMonitorByWholeUnitsAndReportsTheNewLevel() async {
        let world = World()
        let model = world.model()
        await model.refresh()
        let levels = await model.adjust(.brightness, by: KeyRouting.step, displays: [3])
        await model.settle()
        #expect(world.monitor.value(of: .brightness)?.current == 21)
        #expect(levels == [3: 42])
        #expect(model.rows[0].state == .ready(brightness: 42))
    }

    @Test func aKeyStepWorksBeforeTheValueWasEverRead() async {
        let world = World()
        let model = world.model()
        await model.refresh()
        let levels = await model.adjust(.volume, by: -KeyRouting.step, displays: [3])
        #expect(levels.isEmpty, "this monitor has no volume feature")
    }

    @Test func controllableDisplaysExcludeTheBuiltInScreen() async {
        let model = World().model()
        await model.refresh()
        #expect(model.controllableDisplays == [3])
    }
}

extension DisplaysModelTests {
    @Test func keyStepsAreExactOnMonitorsWithMoreThanAHundredUnits() async {
        let monitor = SimulatedMonitor(features: [.brightness: VCPValue(current: 100, maximum: 255)])
        let model = DisplaysModel(catalog: FixedCatalog(list: [
            AttachedDisplay(id: 7, name: "Wide", isBuiltIn: false, sidebandBus: nil, i2cBus: SimulatedI2C(monitor: monitor)),
        ]), pause: NoPause(), clock: InstantClock())
        await model.refresh()
        for _ in 0..<5 { _ = await model.adjust(.brightness, by: KeyRouting.step / 4, displays: [7]) }
        await model.settle()
        let fiveQuarterSteps: UInt16 = 100 + 5 * 4
        #expect(monitor.value(of: .brightness)?.current == fiveQuarterSteps)
    }
}

extension DisplaysModelTests {
    @Test func aKeyPressAfterAPauseStartsFromTheMonitorsRealValue() async {
        let world = World()
        let clock = InstantClock()
        let model = DisplaysModel(catalog: FixedCatalog(list: [
            AttachedDisplay(id: 3, name: "S34C65xV", isBuiltIn: false,
                            sidebandBus: SimulatedHub(monitors: [HubPort(1): world.monitor]), i2cBus: nil),
        ]), pause: NoPause(), clock: clock)
        await model.refresh()
        world.monitor.receive(DDCMessage.setVCP(.brightness, 40).bytes)
        clock.sleep(for: .seconds(3))
        let levels = await model.adjust(.brightness, by: -KeyRouting.step, displays: [3])
        await model.settle()
        #expect(levels == [3: 74])
        #expect(world.monitor.value(of: .brightness)?.current == 37)
    }

    @Test func rapidRepeatsUseTheRememberedValueWithoutReReading() async {
        let world = World()
        let hub = SimulatedHub(monitors: [HubPort(1): world.monitor])
        let model = DisplaysModel(catalog: FixedCatalog(list: [
            AttachedDisplay(id: 3, name: "S34C65xV", isBuiltIn: false, sidebandBus: hub, i2cBus: nil),
        ]), pause: NoPause(), clock: InstantClock())
        await model.refresh()
        let before = hub.requestsSeen
        for _ in 0..<5 { _ = await model.adjust(.brightness, by: KeyRouting.step, displays: [3]) }
        await model.settle()
        #expect(hub.requestsSeen - before <= 5, "only writes; no reads between repeats")
    }
}

extension DisplaysModelTests {
    @Test func muteTogglesOnTheMonitorAndReportsTheNewState() async {
        let monitor = SimulatedMonitor(features: [.brightness: VCPValue(current: 18, maximum: 50),
                                                  .mute: VCPValue(current: 2, maximum: 2)])
        let model = DisplaysModel(catalog: FixedCatalog(list: [
            AttachedDisplay(id: 3, name: "S34C65xV", isBuiltIn: false, sidebandBus: nil, i2cBus: SimulatedI2C(monitor: monitor)),
        ]), pause: NoPause(), clock: InstantClock())
        await model.refresh()
        #expect(await model.toggleMute(3) == true)
        await model.settle()
        #expect(monitor.value(of: .mute)?.current == 1)
        #expect(await model.toggleMute(3) == false)
        await model.settle()
        #expect(monitor.value(of: .mute)?.current == 2)
    }

    @Test func displayNamesAreThoseOfControllableDisplays() async {
        let model = World().model()
        await model.refresh()
        #expect(model.controllableDisplayNames.map(\.name) == ["S34C65xV"])
    }
}

extension DisplaysModelTests {
    @Test func levelReadsTheMonitorFresh() async {
        let world = World()
        let model = world.model()
        await model.refresh()
        world.monitor.receive(DDCMessage.setVCP(.brightness, 25).bytes)
        #expect(await model.level(of: .brightness, for: 3) == 50)
    }
}
