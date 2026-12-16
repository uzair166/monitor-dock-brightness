import Testing
import BrightnessCore
import BrightnessKit
import BrightnessTesting

@Suite struct MonitorLinkTests {
    static func monitor() -> SimulatedMonitor {
        SimulatedMonitor(features: [.brightness: VCPValue(current: 18, maximum: 50)])
    }

    static func display(i2c: (any I2CBus)?, hub: (any SidebandBus)?, builtIn: Bool = false) -> AttachedDisplay {
        AttachedDisplay(id: 2, name: "Test", isBuiltIn: builtIn, sidebandBus: hub, i2cBus: i2c)
    }

    @Test func usesDirectDDCWhenTheMonitorAnswersIt() throws {
        let display = Self.display(i2c: SimulatedI2C(monitor: Self.monitor()), hub: nil)
        let link = try MonitorLink.probe(display, pause: NoPause()).get()
        #expect(link.route == .direct)
        #expect(try link.read(.brightness).current == 18)
    }

    @Test func fallsBackToTheHubWhenTheDockBlocksDirectDDC() throws {
        let monitor = Self.monitor()
        let display = Self.display(i2c: SimulatedI2C(monitor: monitor, blocked: true),
                                   hub: SimulatedHub(monitors: [HubPort(1): monitor]))
        let link = try MonitorLink.probe(display, pause: NoPause()).get()
        #expect(link.route == .hub(HubPort(1)))
        try link.write(.brightness, 30)
        #expect(monitor.value(of: .brightness)?.current == 30)
    }

    @Test func findsTheMonitorOnWhicheverHubPortItIs() throws {
        let display = Self.display(i2c: nil, hub: SimulatedHub(monitors: [HubPort(3): Self.monitor()]))
        #expect(try MonitorLink.probe(display, pause: NoPause()).get().route == .hub(HubPort(3)))
    }

    @Test(arguments: [
        (false, false, false, Unreachable.noChannel),
        (true, false, false, .noAnswer),
        (false, true, false, .noAnswer),
        (false, false, true, .builtIn),
    ])
    func explainsDisplaysItCannotReach(direct: Bool, hub: Bool, builtIn: Bool, reason: Unreachable) {
        let silent = SimulatedMonitor(features: [:])
        let display = Self.display(i2c: direct ? SimulatedI2C(monitor: silent, blocked: true) : nil,
                                   hub: hub ? SimulatedHub(monitors: [:]) : nil, builtIn: builtIn)
        #expect(MonitorLink.probe(display, pause: NoPause()).map(\.route) == .failure(reason))
    }
}

extension MonitorLinkTests {
    @Test func doesNotQueryTheHubWhenDirectDDCWorks() throws {
        let hub = SimulatedHub(monitors: [HubPort(1): Self.monitor()])
        let display = Self.display(i2c: SimulatedI2C(monitor: Self.monitor()), hub: hub)
        _ = try MonitorLink.probe(display, pause: NoPause()).get()
        #expect(hub.requestsSeen == 0)
    }
}
