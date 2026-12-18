/// One brightness level from −100 to 100. 0…100 is the monitor's backlight; below 0 the backlight stays at its
/// minimum and the picture itself is darkened in software (ARCHITECTURE D14), for night use.
public enum Dimming {
    public static let lowest = -100.0
    /// The bottom of the range is pure black (owner request: "like you can't see anything").
    static let darkestPicture = 0.0

    public static func pictureFactor(level: Double) -> Double {
        let level = clamp(level)
        guard level < 0 else { return 1 }
        return 1 - (level / lowest) * (1 - darkestPicture)
    }

    /// The share of a bar or slider given to the night (dimming) zone, on the left. The backlight keeps the
    /// rest, so normal steps stay as wide as before; down always empties the bar, and empty is pure black.
    public static let nightZone = 0.25

    /// Where `level` sits on a 0…1 bar: 0 = pure black, `nightZone` = backlight minimum, 1 = full backlight.
    public static func barPosition(level: Double) -> Double {
        let level = clamp(level)
        return level < 0
            ? nightZone * (1 - level / lowest)
            : nightZone + (1 - nightZone) * level / 100
    }

    public static func level(barPosition position: Double) -> Double {
        let position = min(max(position.isFinite ? position : nightZone, 0), 1)
        return position < nightZone
            ? lowest * (1 - position / nightZone)
            : (position - nightZone) / (1 - nightZone) * 100
    }

    public static func backlightPercent(level: Double) -> Double { max(clamp(level), 0) }

    public static func clamp(_ level: Double) -> Double {
        guard level.isFinite else { return 0 }
        return min(max(level, lowest), 100)
    }

    /// A key step. Crossing zero stops at zero, so the backlight and the software dimming never change in the
    /// same step and every step back retraces it.
    public static func step(from level: Double, by delta: Double) -> Double {
        let next = clamp(level + delta)
        if level < 0, next > 0 { return 0 }
        if level > 0, next < 0 { return 0 }
        return next
    }
}
