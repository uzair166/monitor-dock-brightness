// Presses a keyboard media key the way the keyboard does (NX_SYSDEFINED aux-control events, down then up).
// Usage: swift media-key.swift brightness-up|brightness-down|volume-up|volume-down|mute [shift] [option] [control]
import AppKit

let codes = ["brightness-up": NX_KEYTYPE_BRIGHTNESS_UP, "brightness-down": NX_KEYTYPE_BRIGHTNESS_DOWN,
             "volume-up": NX_KEYTYPE_SOUND_UP, "volume-down": NX_KEYTYPE_SOUND_DOWN, "mute": NX_KEYTYPE_MUTE]
let code = Int(codes[CommandLine.arguments[1]]!)
var flags: NSEvent.ModifierFlags = []
if CommandLine.arguments.contains("shift") { flags.insert(.shift) }
if CommandLine.arguments.contains("option") { flags.insert(.option) }
if CommandLine.arguments.contains("control") { flags.insert(.control) }
for state in [0xA, 0xB] {
    let event = NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)).union(flags),
                                   timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil,
                                   subtype: 8, data1: (code << 16) | (state << 8), data2: -1)
    event?.cgEvent?.post(tap: .cghidEventTap)
    usleep(50_000)
}
print("pressed \(CommandLine.arguments[1])")
