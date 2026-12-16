import BrightnessCore
import CoreGraphics
import Observation

public enum RowState: Equatable, Sendable {
    case reading
    case ready(brightness: Double)
    case unreachable(Unreachable)
    /// The monitor answered before but not this time.
    case lost
}

public struct DisplayRow: Identifiable, Equatable, Sendable {
    public let id: CGDirectDisplayID
    public let name: String
    public let route: Route?
    public var state: RowState
}

/// What the popover shows. Routes are probed once per display and kept; opening the popover only re-reads
/// values. Slider moves update the row at once and reach the monitor through its coalescing queue.
@MainActor
@Observable
public final class DisplaysModel {
    public private(set) var rows: [DisplayRow] = []

    private struct Connection {
        let controller: MonitorController
        let route: Route
        var scale: VCPScale
        var lastRaw: UInt16
    }

    @ObservationIgnored private let catalog: any DisplayCatalog
    @ObservationIgnored private let pause: any Pause
    @ObservationIgnored private let clock: any MonitorClock
    @ObservationIgnored private var connections: [CGDirectDisplayID: Connection] = [:]
    @ObservationIgnored private var unreachable: [CGDirectDisplayID: Unreachable] = [:]

    public init(catalog: any DisplayCatalog, pause: any Pause = ThreadPause(), clock: any MonitorClock = SystemMonitorClock()) {
        self.catalog = catalog
        self.pause = pause
        self.clock = clock
    }

    /// Re-reads values. Displays not seen before (or all, with `reprobe`) are probed for a route first.
    public func refresh(reprobe: Bool = false) async {
        let catalog = catalog
        let displays = await Task.detached { catalog.displays() }.value
            .sorted { ($0.isBuiltIn ? 1 : 0, $0.id) < ($1.isBuiltIn ? 1 : 0, $1.id) }
        if reprobe {
            connections = [:]
            unreachable = [:]
        }
        let present = Set(displays.map(\.id))
        connections = connections.filter { present.contains($0.key) }
        unreachable = unreachable.filter { present.contains($0.key) }

        for display in displays where connections[display.id] == nil && unreachable[display.id] == nil {
            await probe(display)
        }
        rows = displays.map { display in
            if let reason = unreachable[display.id] {
                return DisplayRow(id: display.id, name: display.name, route: nil, state: .unreachable(reason))
            }
            return DisplayRow(id: display.id, name: display.name, route: connections[display.id]?.route, state: .reading)
        }
        for display in displays {
            guard let connection = connections[display.id] else { continue }
            let value = try? await connection.controller.read(.brightness)
            update(display.id) { row in
                guard let value else { return row.state = .lost }
                row.state = .ready(brightness: Double(VCPScale(maximum: value.maximum).percent(fromRaw: value.current)))
            }
            if let value {
                connections[display.id]?.scale = VCPScale(maximum: value.maximum)
                connections[display.id]?.lastRaw = value.current
            }
        }
    }

    public func setBrightness(_ percent: Double, for id: CGDirectDisplayID) {
        guard let connection = connections[id] else { return }
        let raw = connection.scale.raw(fromSlider: percent)
        update(id) { $0.state = .ready(brightness: Double(connection.scale.percent(fromRaw: raw))) }
        guard raw != connection.lastRaw else { return }
        connections[id]?.lastRaw = raw
        connection.controller.set(.brightness, raw)
    }

    /// Waits until every requested change has been sent (tests and quitting).
    public func settle() async {
        for connection in connections.values { await connection.controller.settle() }
    }

    private func probe(_ display: AttachedDisplay) async {
        let pause = pause
        let result = await Task.detached { MonitorLink.probe(display, pause: pause) }.value
        switch result {
        case .success(let link):
            let controller = MonitorController(channel: link, label: "display-\(display.id)", clock: clock)
            connections[display.id] = Connection(controller: controller, route: link.route,
                                                  scale: VCPScale(maximum: 100), lastRaw: 0)
        case .failure(let reason):
            unreachable[display.id] = reason
        }
    }

    private func update(_ id: CGDirectDisplayID, _ change: (inout DisplayRow) -> Void) {
        guard let index = rows.firstIndex(where: { $0.id == id }) else { return }
        change(&rows[index])
    }
}
