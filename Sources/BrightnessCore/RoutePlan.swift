/// How DDC/CI reaches a monitor (ARCHITECTURE D2).
public enum Route: Equatable, Hashable, Sendable {
    case direct
    case hub(HubPort)
}

/// Why a display can't be controlled. Each case maps to a message that tells the user what to do.
public enum Unreachable: Equatable, Sendable {
    /// The Mac's own screen: macOS controls it.
    case builtIn
    /// macOS exposes no DDC path to this display (for example DisplayLink, AirPlay or Sidecar).
    case noChannel
    /// A path exists but the monitor never answered (DDC/CI off in its menu, or blocked on the way).
    case noAnswer
}

public enum RoutePlan {
    /// Routes to probe, cheapest and most common first.
    public static func candidates(hasDirect: Bool, hubPorts: [HubPort]) -> [Route] {
        (hasDirect ? [.direct] : []) + hubPorts.sorted { $0.number < $1.number }.map(Route.hub)
    }

    public static func unreachable(isBuiltIn: Bool, hasDirect: Bool, hasHub: Bool) -> Unreachable {
        if isBuiltIn { return .builtIn }
        return hasDirect || hasHub ? .noAnswer : .noChannel
    }
}
