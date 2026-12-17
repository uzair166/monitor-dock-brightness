import Testing
import BrightnessCore
import BrightnessKit
import BrightnessTesting

final class FakeMacBrightness: MacBrightnessSource, @unchecked Sendable {
    var level: Double? = 0.5
    private var handler: (@Sendable (Double) -> Void)?
    func current() -> Double? { level }
    func observe(_ onChange: @escaping @Sendable (Double) -> Void) -> Bool { handler = onChange; return true }
    func stop() { handler = nil }
    func change(to value: Double) { level = value; handler?(value) }
    var isObserving: Bool { handler != nil }
}

@MainActor
@Suite struct BrightnessSyncTests {
    static func setup() async -> (DisplaysModel, SimulatedMonitor, FakeMacBrightness, BrightnessSync) {
        let monitor = SimulatedMonitor(features: [.brightness: VCPValue(current: 18, maximum: 50)])
        let model = DisplaysModel(catalog: FixedCatalog(list: [
            AttachedDisplay(id: 3, name: "S34C65xV", isBuiltIn: false, sidebandBus: nil, i2cBus: SimulatedI2C(monitor: monitor)),
        ]), pause: NoPause(), clock: InstantClock())
        await model.refresh()
        let mac = FakeMacBrightness()
        return (model, monitor, mac, BrightnessSync(model: model, source: mac))
    }

    @Test func turningSyncOnMatchesTheMonitorToTheMacRightAway() async {
        let (model, monitor, _, sync) = await Self.setup()
        #expect(sync.start())
        await model.settle()
        #expect(monitor.value(of: .brightness)?.current == 25)
    }

    @Test func theMonitorFollowsLaterMacChanges() async {
        let (model, monitor, mac, sync) = await Self.setup()
        _ = sync.start()
        mac.change(to: 0.8)
        await Task.yield()
        await model.settle()
        #expect(monitor.value(of: .brightness)?.current == 40)
    }

    @Test func turningSyncOffStopsFollowing() async {
        let (model, monitor, mac, sync) = await Self.setup()
        _ = sync.start()
        await model.settle()
        sync.stop()
        #expect(!mac.isObserving)
        mac.change(to: 1.0)
        await model.settle()
        #expect(monitor.value(of: .brightness)?.current == 25)
    }

    @Test(arguments: [(0.0, 0.0), (0.389, 38.9), (1.0, 100.0), (-0.2, 0.0), (1.7, 100.0)])
    func macLevelsMapToTheSamePercentage(mac: Double, percent: Double) {
        #expect(abs(BrightnessSync.percent(fromMac: mac) - percent) < 0.0001)
    }
}
