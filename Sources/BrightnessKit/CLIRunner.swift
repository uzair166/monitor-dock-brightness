import BrightnessCore
import Foundation

/// Runs a parsed `Command` against the attached displays. Output goes through `print`, so tests capture it.
public struct CLIRunner: Sendable {
    public enum Exit: Int32, Sendable { case ok = 0, failure = 1, usage = 2 }

    private let catalog: any DisplayCatalog
    private let pause: any Pause
    private let version: String
    private let print: @Sendable (String) -> Void

    public init(catalog: any DisplayCatalog, pause: any Pause = ThreadPause(), version: String,
                print: @escaping @Sendable (String) -> Void) {
        self.catalog = catalog
        self.pause = pause
        self.version = version
        self.print = print
    }

    public func run(_ arguments: [String]) -> Exit {
        switch Command.parse(arguments) {
        case .failure(let error):
            print("error: \(Self.describe(error))\n\n\(Self.usage)")
            return .usage
        case .success(.help):
            print(Self.usage)
            return .ok
        case .success(.version):
            print(version)
            return .ok
        case .success(.list):
            return list()
        case .success(.doctor):
            return doctor()
        case .success(.get(let code, let selector, let raw)):
            return forEachSelected(selector) { (name: String, link: MonitorLink) throws(TunnelError) in
                let value = try link.read(code)
                print("\(name): \(Self.format(value, raw: raw))")
            }
        case .success(.set(let code, let adjustment, let selector, let raw)):
            return forEachSelected(selector) { (name: String, link: MonitorLink) throws(TunnelError) in
                let current = try link.read(code)
                let scale = VCPScale(maximum: current.maximum)
                let target = Self.target(adjustment, current: current, scale: scale, raw: raw)
                try link.write(code, target)
                print("\(name): \(Self.format(VCPValue(current: target, maximum: current.maximum), raw: raw))")
            }
        }
    }

    private func list() -> Exit {
        let displays = catalog.displays()
        if displays.isEmpty { print("No displays found.") }
        for (index, display) in displays.enumerated() {
            let status: String
            switch MonitorLink.probe(display, pause: pause) {
            case .success(let link):
                let brightness = (try? link.read(.brightness)).map { Self.format($0, raw: false) } ?? "unreadable"
                status = "\(Self.describe(link.route)) · brightness \(brightness)"
            case .failure(let reason):
                status = Self.describe(reason)
            }
            print("\(index + 1)  \(display.name) — \(status)")
        }
        return .ok
    }

    private func doctor() -> Exit {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        print("monitor-dock-brightness \(version)")
        print("macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion), \(Self.architecture)")
        print("private display API: \(PrivateIOKit.shared == nil ? "missing" : "available")")
        for (index, display) in catalog.displays().enumerated() {
            print("\ndisplay \(index + 1): \(display.name)\(display.isBuiltIn ? " (built-in)" : "")")
            print("  direct DDC channel: \(display.i2cBus == nil ? "no" : "yes")")
            print("  MST hub on connection: \(display.sidebandBus == nil ? "no" : "yes")")
            if let bus = display.sidebandBus {
                let ports = (try? SidebandTunnel(bus: bus, pause: pause).sinkPorts()).map { $0.map(\.number) }
                print("  hub ports with a monitor: \(ports.map { "\($0)" } ?? "no answer")")
            }
            let clock = ContinuousClock()
            var result: Result<MonitorLink, Unreachable>?
            let elapsed = clock.measure { result = MonitorLink.probe(display, pause: pause) }
            switch result {
            case .success(let link)?:
                print("  route: \(Self.describe(link.route)) (probe \(elapsed.formatted(.units(allowed: [.milliseconds]))))")
                for (name, code) in Command.featureNames {
                    let value = (try? link.read(code)).map { "\($0.current)/\($0.maximum)" } ?? "unsupported"
                    print("  \(name): \(value)")
                }
            case .failure(let reason)?:
                print("  route: none — \(Self.describe(reason))")
            case nil:
                break
            }
        }
        return .ok
    }

    private func forEachSelected(_ selector: String?, _ body: (String, MonitorLink) throws(TunnelError) -> Void) -> Exit {
        let displays = Self.select(selector, from: catalog.displays())
        let reachable = displays.compactMap { display in
            (try? MonitorLink.probe(display, pause: pause).get()).map { (display.name, $0) }
        }
        guard !reachable.isEmpty else {
            print(selector.map { "No controllable display matches “\($0)”. Run `monitor-dock-brightness list`." }
                ?? "No controllable external display found. Run `monitor-dock-brightness doctor` for details.")
            return .failure
        }
        var exit = Exit.ok
        for (name, link) in reachable {
            do throws(TunnelError) {
                try body(name, link)
            } catch {
                print("\(name): \(Self.describe(error))")
                exit = .failure
            }
        }
        return exit
    }

    static func select(_ selector: String?, from displays: [AttachedDisplay]) -> [AttachedDisplay] {
        guard let selector else { return displays.filter { !$0.isBuiltIn } }
        if let index = Int(selector), displays.indices.contains(index - 1) { return [displays[index - 1]] }
        return displays.filter { $0.name.localizedCaseInsensitiveContains(selector) }
    }

    static func target(_ adjustment: Adjustment, current: VCPValue, scale: VCPScale, raw: Bool) -> UInt16 {
        if raw {
            switch adjustment {
            case .absolute(let value): return scale.clamp(raw: value)
            case .relative(let delta): return scale.clamp(raw: Int(current.current) + delta)
            }
        }
        switch adjustment {
        case .absolute(let value): return scale.raw(fromPercent: UInt16(max(0, min(value, 100))))
        case .relative(let delta): return scale.raw(current.current, steppedBy: delta)
        }
    }

    static func format(_ value: VCPValue, raw: Bool) -> String {
        raw ? "\(value.current)/\(value.maximum)" : "\(VCPScale(maximum: value.maximum).percent(fromRaw: value.current))%"
    }

    static func describe(_ route: Route) -> String {
        switch route {
        case .direct: "direct"
        case .hub(let port): "through dock (hub port \(port.number))"
        }
    }

    static func describe(_ reason: Unreachable) -> String {
        switch reason {
        case .builtIn: "built-in display, controlled by macOS"
        case .noChannel: "macOS gives no control channel to this display (for example DisplayLink, AirPlay or Sidecar)"
        case .noAnswer: "the monitor didn't answer; check that DDC/CI is on in its menu"
        }
    }

    static func describe(_ error: TunnelError) -> String {
        switch error {
        case .ddc(.unsupportedCode): "this monitor doesn't support that setting"
        case .noReply, .rejected, .bus, .ddc: "the monitor didn't respond; try again"
        }
    }

    static func describe(_ error: UsageError) -> String {
        switch error {
        case .missingFeature: "say which setting: brightness, contrast, volume, mute, input or a hex code like 0x10"
        case .missingValue: "say the value, e.g. 40, +10 or -10"
        case .missingDisplay: "--display needs a number from `list` or part of a name"
        case .unknownFeature(let word): "unknown setting “\(word)”"
        case .invalidValue(let word): "“\(word)” isn't a valid value"
        case .unknownCommand(let word): "unknown command “\(word)”"
        case .unknownOption(let word): "unknown option “\(word)”"
        }
    }

    private static var architecture: String {
        #if arch(arm64)
        "Apple silicon"
        #else
        "Intel"
        #endif
    }

    static let usage = """
    usage: monitor-dock-brightness [command]

      list                          show displays, how they're reached and their brightness (default)
      get <setting>                 print a setting, e.g. get brightness
      set <setting> <value>         set a value: 40 (percent), +10 or -10 (relative)
      doctor                        print a report to include in bug reports

    settings: brightness, contrast, volume, mute, input, or a VCP code such as 0x10
    options:  --display <n|name>    only this display (default: all external displays)
              --raw                 use the monitor's own scale instead of percent
              --version, --help
    """
}
