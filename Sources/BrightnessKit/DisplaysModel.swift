import BrightnessCore
import CoreGraphics
import Observation
import os

private let log = Logger(subsystem: "io.github.uzair166.MonitorDockBrightness", category: "model")

public enum RowState: Equatable, Sendable {
    case reading
    case ready(brightness: Double)
    case unreachable(Unreachable)
    /// The monitor answered before but not this time.
    case lost
}

public struct Feature: Equatable, Sendable {
    public let code: VCPCode
    public var percent: Double
    public init(code: VCPCode, percent: Double) {
        self.code = code
        self.percent = percent
    }
}

public struct DisplayRow: Identifiable, Equatable, Sendable {
    public let id: CGDirectDisplayID
    public let name: String
    public let route: Route?
    public var state: RowState
    /// Contrast and volume, if the monitor reports them; nil until loaded.
    public var extras: [Feature]?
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
        var known: [VCPCode: (scale: VCPScale, lastRaw: UInt16, syncedAt: ContinuousClock.Instant)] = [:]
    }

    public static let extraFeatures: [VCPCode] = [.contrast, .volume]
    /// A remembered value older than this is re-read before a key step, because the monitor's own buttons,
    /// the CLI or another app may have changed it. Repeats within a burst of presses use the fresh value.
    static let staleAfter = Duration.seconds(2)

    @ObservationIgnored private let dimmer: (any PictureDimmer)?
    /// Software dimming below the backlight's minimum, per display (−50…0; 0 = none). See `Dimming`.
    @ObservationIgnored private var dimLevels: [CGDirectDisplayID: Double] = [:]
    @ObservationIgnored private let catalog: any DisplayCatalog
    @ObservationIgnored private let pause: any Pause
    @ObservationIgnored private let clock: any MonitorClock
    @ObservationIgnored private var connections: [CGDirectDisplayID: Connection] = [:]
    @ObservationIgnored private var unreachable: [CGDirectDisplayID: Unreachable] = [:]

    public init(catalog: any DisplayCatalog, pause: any Pause = ThreadPause(), clock: any MonitorClock = SystemMonitorClock(),
                dimmer: (any PictureDimmer)? = nil) {
        self.dimmer = dimmer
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
                return DisplayRow(id: display.id, name: display.name, route: nil, state: .unreachable(reason), extras: nil)
            }
            return DisplayRow(id: display.id, name: display.name, route: connections[display.id]?.route, state: .reading,
                              extras: nil)
        }
        for display in displays {
            guard let connection = connections[display.id] else { continue }
            let value = try? await connection.controller.read(.brightness)
            if let value, value.current > 0 { undim(display.id) }
            let dimmed = dimLevels[display.id]
            update(display.id) { row in
                guard let value else { return row.state = .lost }
                row.state = .ready(brightness: dimmed ?? Double(VCPScale(maximum: value.maximum).percent(fromRaw: value.current)))
            }
            if let value { remember(value, .brightness, display.id) }
        }
    }

    /// Reads contrast and volume; features the monitor doesn't report are left out.
    public func loadExtras(for id: CGDirectDisplayID) async {
        guard let controller = connections[id]?.controller else { return }
        var extras: [Feature] = []
        for code in Self.extraFeatures {
            guard let value = try? await controller.read(code), value.maximum > 0 else { continue }
            remember(value, code, id)
            extras.append(Feature(code: code, percent: Double(VCPScale(maximum: value.maximum).percent(fromRaw: value.current))))
        }
        update(id) { $0.extras = extras }
    }

    /// The brightness slider: 0…100 is the backlight, below 0 dims the picture (backlight at its minimum).
    public func setBrightness(_ level: Double, for id: CGDirectDisplayID) {
        log.info("setBrightness \(level, privacy: .public) display \(id, privacy: .public) dimmer \(self.dimmer != nil, privacy: .public)")
        let level = dimmer == nil ? max(level, 0) : Dimming.clamp(level)
        if level < 0 {
            dimTo(level, for: id)
        } else {
            undim(id)
            set(.brightness, level, for: id)
        }
    }

    private func dimTo(_ level: Double, for id: CGDirectDisplayID) {
        guard connections[id]?.known[.brightness] != nil else {
            return log.info("dimTo skipped: brightness not known for \(id, privacy: .public)")
        }
        log.info("dimTo \(level, privacy: .public) factor \(Dimming.pictureFactor(level: level), privacy: .public)")
        apply(.brightness, 0, for: id)
        dimLevels[id] = level
        dimmer?.dim(id, to: Dimming.pictureFactor(level: level))
        update(id) { $0.state = .ready(brightness: level) }
    }

    private func undim(_ id: CGDirectDisplayID) {
        guard dimLevels.removeValue(forKey: id) != nil else { return }
        dimmer?.dim(id, to: 1)
    }

    /// Moves a feature to `percent` (a slider position). The row shows the value the monitor will have.
    public func set(_ code: VCPCode, _ percent: Double, for id: CGDirectDisplayID) {
        guard let known = connections[id]?.known[code] else { return }
        apply(code, known.scale.raw(fromSlider: percent), for: id)
    }

    public var controllableDisplays: Set<CGDirectDisplayID> { Set(connections.keys) }

    public var controllableDisplayNames: [(id: UInt32, name: String)] {
        rows.filter { connections[$0.id] != nil }.map { ($0.id, $0.name) }
    }

    /// The feature's current level on the monitor, read fresh.
    public func level(of code: VCPCode, for id: CGDirectDisplayID) async -> Double? {
        guard let controller = connections[id]?.controller,
              let value = try? await controller.read(code), value.maximum > 0 else { return nil }
        remember(value, code, id)
        return Double(VCPScale(maximum: value.maximum).percent(fromRaw: value.current))
    }

    /// Flips the monitor's audio mute. Returns whether it is now muted, or nil if the monitor can't mute.
    public func toggleMute(_ id: CGDirectDisplayID) async -> Bool? {
        guard let controller = connections[id]?.controller,
              let current = try? await controller.read(.mute) else { return nil }
        let next = AudioRouting.toggledMute(current.current)
        controller.set(.mute, next)
        return next == 1
    }

    /// Steps a feature on each display (keyboard keys) and returns the new level of each, for the HUD.
    /// A feature never read before is read first; displays without it are left out.
    public func adjust(_ code: VCPCode, by percent: Double, displays: [CGDirectDisplayID]) async -> [CGDirectDisplayID: Double] {
        var levels: [CGDirectDisplayID: Double] = [:]
        for id in displays {
            let isStale = connections[id]?.known[code].map { clock.now - $0.syncedAt > Self.staleAfter } ?? true
            if isStale, let controller = connections[id]?.controller,
               let value = try? await controller.read(code), value.maximum > 0 {
                remember(value, code, id)
            }
            guard let known = connections[id]?.known[code] else { continue }
            let dimmed = dimLevels[id] ?? 0
            if code == .brightness, dimmer != nil, dimmed < 0 || (known.lastRaw == 0 && percent < 0) {
                let next = Dimming.keyStep(from: dimmed, by: percent)
                if next < 0 { dimTo(next, for: id) } else { undim(id); update(id) { $0.state = .ready(brightness: 0) } }
                levels[id] = next
                continue
            }
            levels[id] = apply(code, known.scale.raw(known.lastRaw, steppedBy: percent), for: id)
        }
        return levels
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
            connections[display.id] = Connection(controller: controller, route: link.route)
        case .failure(let reason):
            unreachable[display.id] = reason
        }
    }

    /// Shows `raw` in the row and sends it (unless the monitor already has it). Returns the shown percent.
    @discardableResult
    private func apply(_ code: VCPCode, _ raw: UInt16, for id: CGDirectDisplayID) -> Double {
        guard let connection = connections[id], let known = connection.known[code] else { return 0 }
        let shown = Double(known.scale.percent(fromRaw: raw))
        update(id) { row in
            if code == .brightness {
                row.state = .ready(brightness: shown)
            } else if let index = row.extras?.firstIndex(where: { $0.code == code }) {
                row.extras?[index].percent = shown
            }
        }
        connections[id]?.known[code]?.syncedAt = clock.now
        if raw != known.lastRaw {
            connections[id]?.known[code]?.lastRaw = raw
            connection.controller.set(code, raw)
        }
        return shown
    }

    private func remember(_ value: VCPValue, _ code: VCPCode, _ id: CGDirectDisplayID) {
        connections[id]?.known[code] = (VCPScale(maximum: value.maximum), value.current, clock.now)
    }

    private func update(_ id: CGDirectDisplayID, _ change: (inout DisplayRow) -> Void) {
        guard let index = rows.firstIndex(where: { $0.id == id }) else { return }
        change(&rows[index])
    }
}
