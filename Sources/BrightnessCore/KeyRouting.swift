public enum MediaKey: Hashable, Sendable { case brightnessUp, brightnessDown, volumeUp, volumeDown, mute }

public struct KeyModifiers: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let shift = KeyModifiers(rawValue: 1)
    public static let option = KeyModifiers(rawValue: 2)
    public static let control = KeyModifiers(rawValue: 4)
}

public struct KeyContext: Sendable {
    public let brightnessKeysEnabled: Bool
    public let volumeKeysEnabled: Bool
    public let pointerDisplay: UInt32?
    public let controllableDisplays: Set<UInt32>
    public let audioMonitor: UInt32?
    public init(brightnessKeysEnabled: Bool, volumeKeysEnabled: Bool, pointerDisplay: UInt32?,
                controllableDisplays: Set<UInt32>, audioMonitor: UInt32?) {
        self.brightnessKeysEnabled = brightnessKeysEnabled
        self.volumeKeysEnabled = volumeKeysEnabled
        self.pointerDisplay = pointerDisplay
        self.controllableDisplays = controllableDisplays
        self.audioMonitor = audioMonitor
    }
}

public enum KeyDecision: Equatable, Sendable {
    case passThrough
    case adjust(VCPCode, percent: Double, displays: [UInt32])
    case toggleMute(display: UInt32)
}

/// Which media key presses this app handles, and how. Anything it doesn't handle is passed back to macOS
/// untouched, so the built-in display, other speakers and macOS's own shortcuts keep working.
public enum KeyRouting {
    /// macOS moves brightness and volume in 16 steps.
    public static let step = 100.0 / 16

    public static func decide(_ key: MediaKey, modifiers: KeyModifiers, context: KeyContext) -> KeyDecision {
        if modifiers == [.option] { return .passThrough }
        let size = modifiers.isSuperset(of: [.option, .shift]) ? step / 4 : step
        switch key {
        case .brightnessUp, .brightnessDown:
            guard context.brightnessKeysEnabled else { return .passThrough }
            let displays = modifiers.contains(.control)
                ? context.controllableDisplays.sorted()
                : context.pointerDisplay.flatMap { context.controllableDisplays.contains($0) ? [$0] : nil } ?? []
            guard !displays.isEmpty else { return .passThrough }
            return .adjust(.brightness, percent: key == .brightnessUp ? size : -size, displays: displays)
        case .volumeUp, .volumeDown, .mute:
            guard context.volumeKeysEnabled, let monitor = context.audioMonitor,
                  context.controllableDisplays.contains(monitor) else { return .passThrough }
            if key == .mute { return .toggleMute(display: monitor) }
            return .adjust(.volume, percent: key == .volumeUp ? size : -size, displays: [monitor])
        }
    }
}
