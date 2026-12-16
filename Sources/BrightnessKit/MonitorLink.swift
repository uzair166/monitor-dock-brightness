import BrightnessCore

extension Unreachable: Error {}

/// A working DDC/CI connection to one monitor, over whichever route answered.
public struct MonitorLink: Sendable {
    public let route: Route
    private let channel: Channel

    private enum Channel: Sendable {
        case direct(DirectDDC)
        case hub(SidebandTunnel, HubPort)
    }

    public func read(_ code: VCPCode) throws(TunnelError) -> VCPValue {
        switch channel {
        case .direct(let ddc): try ddc.read(code)
        case .hub(let tunnel, let port): try tunnel.read(code, port: port)
        }
    }

    public func write(_ code: VCPCode, _ value: UInt16) throws(TunnelError) {
        switch channel {
        case .direct(let ddc): try ddc.write(code, value)
        case .hub(let tunnel, let port): try tunnel.write(code, value, port: port)
        }
    }

    private static func answering(_ link: MonitorLink) -> MonitorLink? {
        (try? link.read(.brightness)) != nil ? link : nil
    }

    /// Finds the first route on which the monitor answers a brightness read.
    public static func probe(_ display: AttachedDisplay, pause: any Pause = ThreadPause()) -> Result<MonitorLink, Unreachable> {
        let unreachable = RoutePlan.unreachable(isBuiltIn: display.isBuiltIn, hasDirect: display.i2cBus != nil,
                                                hasHub: display.sidebandBus != nil)
        guard !display.isBuiltIn else { return .failure(unreachable) }
        if let bus = display.i2cBus,
           answering(MonitorLink(route: .direct, channel: .direct(DirectDDC(bus: bus, pause: pause, attempts: 1)))) != nil {
            return .success(MonitorLink(route: .direct, channel: .direct(DirectDDC(bus: bus, pause: pause))))
        }
        if let bus = display.sidebandBus {
            let tunnel = SidebandTunnel(bus: bus, pause: pause)
            let ports = (try? tunnel.sinkPorts()) ?? []
            for case .hub(let port) in RoutePlan.candidates(hasDirect: false, hubPorts: ports) {
                if let link = answering(MonitorLink(route: .hub(port), channel: .hub(tunnel, port))) {
                    return .success(link)
                }
            }
        }
        return .failure(unreachable)
    }
}
