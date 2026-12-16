// Drags with the left button from one global point to another in 60 Hz steps, like a person dragging a
// slider. Usage: swift drag.swift <fromX> <fromY> <toX> <toY> [milliseconds]
import CoreGraphics
import Foundation

let a = CommandLine.arguments.dropFirst().compactMap(Double.init)
let from = CGPoint(x: a[0], y: a[1]), to = CGPoint(x: a[2], y: a[3])
let steps = max(1, Int((a.count > 4 ? a[4] : 400) / 16))
let source = CGEventSource(stateID: .hidSystemState)
func post(_ type: CGEventType, _ point: CGPoint) {
    CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
}
post(.mouseMoved, from); usleep(100_000)
post(.leftMouseDown, from); usleep(60_000)
for step in 1...steps {
    let t = Double(step) / Double(steps)
    post(.leftMouseDragged, CGPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t))
    usleep(16_000)
}
post(.leftMouseUp, to)
print("dragged \(Int(from.x)),\(Int(from.y)) -> \(Int(to.x)),\(Int(to.y)) in \(steps) steps")
