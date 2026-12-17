// Presses Escape (dismisses the frontmost popover or panel). Usage: swift escape.swift
import CoreGraphics
for down in [true, false] {
    CGEvent(keyboardEventSource: nil, virtualKey: 0x35, keyDown: down)?.post(tap: .cghidEventTap)
}
