// Draws the app icon into an .iconset folder: a monitor on its stand with a sun rising behind it.
// Usage: swift scripts/draw-icon.swift <output.iconset>
import AppKit

let output = URL(fileURLWithPath: CommandLine.arguments[1])
try? FileManager.default.removeItem(at: output)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func draw(size: Int) -> Data {
    let s = CGFloat(size)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let c = NSGraphicsContext.current!.cgContext
    c.scaleBy(x: s / 1024, y: s / 1024)

    // Apple's icon grid: an 824 pt rounded square centred in 1024, with room for the shadow.
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0x000000, 0.35))
    c.addPath(tilePath)
    c.setFillColor(color(0x1B1F4B))
    c.fillPath()
    c.restoreGState()

    c.saveGState()
    c.addPath(tilePath)
    c.clip()
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let night = CGGradient(colorsSpace: space, colors: [color(0x2A2F7A), color(0x11143A)] as CFArray, locations: [0, 1])!
    c.drawLinearGradient(night, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])

    // The sun rising behind the monitor: a soft glow, then the disc and its rays.
    let sun = CGPoint(x: 512, y: 600)
    let glow = CGGradient(colorsSpace: space, colors: [color(0xFFB547, 0.85), color(0xFF7A3D, 0.0)] as CFArray,
                          locations: [0, 1])!
    c.drawRadialGradient(glow, startCenter: sun, startRadius: 0, endCenter: sun, endRadius: 400, options: [])
    c.setStrokeColor(color(0xFFD27A))
    c.setLineCap(.round)
    c.setLineWidth(30)
    for index in 0..<9 {
        let angle = CGFloat.pi * (0.1 + 0.8 * CGFloat(index) / 8)
        c.move(to: CGPoint(x: sun.x + cos(angle) * 230, y: sun.y + sin(angle) * 230))
        c.addLine(to: CGPoint(x: sun.x + cos(angle) * 300, y: sun.y + sin(angle) * 300))
    }
    c.strokePath()
    c.setFillColor(color(0xFFC861))
    c.fillEllipse(in: CGRect(x: sun.x - 170, y: sun.y - 170, width: 340, height: 340))

    // The monitor: bezel, warm lit screen, neck and foot.
    let bezel = CGRect(x: 222, y: 330, width: 580, height: 360)
    c.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: color(0x000000, 0.45))
    c.addPath(CGPath(roundedRect: bezel, cornerWidth: 34, cornerHeight: 34, transform: nil))
    c.setFillColor(color(0xF4F5FA))
    c.fillPath()
    c.setShadow(offset: .zero, blur: 0, color: nil)
    let screen = bezel.insetBy(dx: 24, dy: 24)
    c.saveGState()
    c.addPath(CGPath(roundedRect: screen, cornerWidth: 14, cornerHeight: 14, transform: nil))
    c.clip()
    let lit = CGGradient(colorsSpace: space, colors: [color(0xFFE2A8), color(0xFF9F5A)] as CFArray, locations: [0, 1])!
    c.drawLinearGradient(lit, start: CGPoint(x: screen.minX, y: screen.maxY), end: CGPoint(x: screen.maxX, y: screen.minY), options: [])
    c.restoreGState()
    c.setFillColor(color(0xD9DBE6))
    c.fill(CGRect(x: 470, y: 250, width: 84, height: 82))
    c.addPath(CGPath(roundedRect: CGRect(x: 380, y: 226, width: 264, height: 34), cornerWidth: 17, cornerHeight: 17, transform: nil))
    c.setFillColor(color(0xF4F5FA))
    c.fillPath()
    c.restoreGState()

    NSGraphicsContext.current = nil
    return rep.representation(using: .png, properties: [:])!
}

for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png"
        try draw(size: points * scale).write(to: output.appendingPathComponent(name))
    }
}
