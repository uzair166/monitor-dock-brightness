// Posts a real left click at global screen coordinates (top-left origin, the same space as Accessibility
// positions). Usage: swift click.swift <x> <y>
import CoreGraphics
import Foundation

let x = Double(CommandLine.arguments[1])!, y = Double(CommandLine.arguments[2])!
let point = CGPoint(x: x, y: y)
let source = CGEventSource(stateID: .hidSystemState)
for type in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
    CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?
        .post(tap: .cghidEventTap)
    usleep(type == .mouseMoved ? 120_000 : 80_000)
}
let actual = CGEvent(source: nil)?.location ?? .zero
print("clicked \(Int(point.x)),\(Int(point.y)); pointer now \(Int(actual.x)),\(Int(actual.y))")
