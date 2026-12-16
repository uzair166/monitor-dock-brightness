public struct AudioOutput: Sendable {
    public let name: String
    public let isDisplayAudio: Bool
    public init(name: String, isDisplayAudio: Bool) {
        self.name = name
        self.isDisplayAudio = isDisplayAudio
    }
}

/// Decides which monitor's speakers the volume keys should drive. macOS names a monitor's DisplayPort/HDMI
/// audio device after its EDID name, the same name the display has.
public enum AudioRouting {
    public static func monitor(output: AudioOutput?, displays: [(id: UInt32, name: String)]) -> UInt32? {
        guard let output, output.isDisplayAudio else { return nil }
        let wanted = normalized(output.name)
        if let match = displays.first(where: { normalized($0.name) == wanted }) { return match.id }
        return displays.count == 1 ? displays[0].id : nil
    }

    /// MCCS audio mute (VCP 0x8D): 1 = muted, 2 = not muted. Any other reading counts as not muted.
    public static func toggledMute(_ current: UInt16) -> UInt16 { current == 1 ? 2 : 1 }

    private static func normalized(_ name: String) -> String {
        name.lowercased().filter { !$0.isWhitespace }
    }
}
