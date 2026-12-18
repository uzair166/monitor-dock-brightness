import CoreGraphics
import Testing
import BrightnessCore
import BrightnessKit
import BrightnessTesting
import os

final class RecordingDimmer: PictureDimmer {
    private let factors = OSAllocatedUnfairLock(initialState: [CGDirectDisplayID: Double]())
    func dim(_ display: CGDirectDisplayID, to factor: Double) { factors.withLock { $0[display] = factor } }
    func factor(_ display: CGDirectDisplayID) -> Double { factors.withLock { $0[display] ?? 1 } }
}

@MainActor
@Suite struct NightDimmingTests {
    static func setup(current: UInt16 = 18) async -> (DisplaysModel, SimulatedMonitor, RecordingDimmer) {
        let monitor = SimulatedMonitor(features: [.brightness: VCPValue(current: current, maximum: 50)])
        let dimmer = RecordingDimmer()
        let model = DisplaysModel(catalog: FixedCatalog(list: [
            AttachedDisplay(id: 3, name: "S34C65xV", isBuiltIn: false, sidebandBus: nil, i2cBus: SimulatedI2C(monitor: monitor)),
        ]), pause: NoPause(), clock: InstantClock(), dimmer: dimmer)
        await model.refresh()
        return (model, monitor, dimmer)
    }

    @Test func draggingBelowZeroDimsThePictureWithTheBacklightAtItsMinimum() async {
        let (model, monitor, dimmer) = await Self.setup()
        model.setBrightness(-25, for: 3)
        await model.settle()
        #expect(monitor.value(of: .brightness)?.current == 0)
        #expect(abs(dimmer.factor(3) - 0.75) < 0.001)
        #expect(model.rows[0].state == .ready(brightness: -25))
    }

    @Test func comingBackAboveZeroRestoresThePicture() async {
        let (model, monitor, dimmer) = await Self.setup()
        model.setBrightness(-25, for: 3)
        model.setBrightness(40, for: 3)
        await model.settle()
        #expect(dimmer.factor(3) == 1)
        #expect(monitor.value(of: .brightness)?.current == 20)
    }

    @Test func keysStepFromTheBacklightIntoDimmingAndBack() async {
        let (model, monitor, dimmer) = await Self.setup(current: 3)
        var levels: [Double] = []
        for _ in 0..<3 { levels.append(await model.adjust(.brightness, by: -KeyRouting.step, displays: [3])[3] ?? .nan) }
        #expect(levels == [0, -6.25, -12.5])
        #expect(dimmer.factor(3) < 1)
        for _ in 0..<2 { levels.append(await model.adjust(.brightness, by: KeyRouting.step, displays: [3])[3] ?? .nan) }
        await model.settle()
        #expect(levels.suffix(2) == [-6.25, 0])
        #expect(dimmer.factor(3) == 1)
        #expect(monitor.value(of: .brightness)?.current == 0)
    }
}

extension NightDimmingTests {
    @Test func reopeningThePopoverKeepsShowingTheDimmedLevel() async {
        let (model, _, dimmer) = await Self.setup()
        model.setBrightness(-20, for: 3)
        await model.settle()
        await model.refresh()
        #expect(model.rows[0].state == .ready(brightness: -20))
        #expect(dimmer.factor(3) < 1)
    }

    @Test func raisingTheBacklightElsewhereEndsTheDimming() async {
        let (model, monitor, dimmer) = await Self.setup()
        model.setBrightness(-20, for: 3)
        await model.settle()
        monitor.receive(DDCMessage.setVCP(.brightness, 25).bytes)
        await model.refresh()
        #expect(model.rows[0].state == .ready(brightness: 50))
        #expect(dimmer.factor(3) == 1)
    }
}
