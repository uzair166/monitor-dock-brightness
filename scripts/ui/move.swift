// Moves the pointer (no click) to global coordinates. Usage: swift move.swift <x> <y>
import CoreGraphics
let a = CommandLine.arguments.dropFirst().compactMap(Double.init)
CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: a[0], y: a[1]), mouseButton: .left)?
    .post(tap: .cghidEventTap)
