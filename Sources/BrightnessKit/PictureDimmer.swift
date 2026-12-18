import CoreGraphics

/// Darkens a display's picture in software (below the backlight's minimum).
public protocol PictureDimmer: Sendable {
    /// Scales the display's picture by `factor` (1 = untouched). macOS undoes it if the app exits.
    func dim(_ display: CGDirectDisplayID, to factor: Double)
}

/// Scales the display's current colour curve, so a calibrated profile keeps its shape (ARCHITECTURE D14).
public final class GammaDimmer: PictureDimmer, @unchecked Sendable {
    private var original: [CGDirectDisplayID: (r: [CGGammaValue], g: [CGGammaValue], b: [CGGammaValue])] = [:]

    public init() {}

    public func dim(_ display: CGDirectDisplayID, to factor: Double) {
        if factor >= 1 {
            guard original.removeValue(forKey: display) != nil else { return }
            CGDisplayRestoreColorSyncSettings()
            for (other, _) in original { apply(other) }
            return
        }
        if original[display] == nil, let curve = Self.curve(of: display) { original[display] = curve }
        apply(display, factor: CGGammaValue(factor))
    }

    private var factors: [CGDirectDisplayID: CGGammaValue] = [:]

    private func apply(_ display: CGDirectDisplayID, factor: CGGammaValue? = nil) {
        if let factor { factors[display] = factor }
        guard let curve = original[display], let factor = factors[display] else { return }
        let scale = { (values: [CGGammaValue]) in values.map { $0 * factor } }
        _ = CGSetDisplayTransferByTable(display, UInt32(curve.r.count), scale(curve.r), scale(curve.g), scale(curve.b))
    }

    private static func curve(of display: CGDirectDisplayID) -> (r: [CGGammaValue], g: [CGGammaValue], b: [CGGammaValue])? {
        let capacity = Int(CGDisplayGammaTableCapacity(display))
        var r = [CGGammaValue](repeating: 0, count: capacity), g = r, b = r
        var count: UInt32 = 0
        guard CGGetDisplayTransferByTable(display, UInt32(capacity), &r, &g, &b, &count) == .success, count > 0 else { return nil }
        return (Array(r.prefix(Int(count))), Array(g.prefix(Int(count))), Array(b.prefix(Int(count))))
    }
}
