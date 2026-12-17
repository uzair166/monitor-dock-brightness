import AppKit
import os
import ApplicationServices
import BrightnessCore

/// Watches the keyboard's brightness and volume keys. Each press is offered to `handle`; if it returns
/// true the press is consumed, otherwise macOS receives it untouched.
@MainActor
final class MediaKeyTap {
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private let handle: (MediaKey, KeyModifiers) -> Bool
    private var heldKeys: Set<MediaKey> = []

    init(handle: @escaping (MediaKey, KeyModifiers) -> Bool) {
        self.handle = handle
    }

    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Shows macOS's Accessibility prompt if the app isn't trusted yet.
    static func requestTrust() {
        // The value of kAXTrustedCheckOptionPrompt; the global itself isn't concurrency-safe to read.
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    var isRunning: Bool { tap.map { CFMachPortIsValid($0) && CGEvent.tapIsEnabled(tap: $0) } ?? false }

    /// Makes sure the tap still receives events: re-enables it, or re-creates it if macOS invalidated it.
    func ensureRunning() {
        guard let tap, !isRunning else { return }
        Logger(subsystem: "io.github.uzair166.MonitorDockBrightness", category: "keys").info("event tap not running; restoring")
        if CFMachPortIsValid(tap) {
            CGEvent.tapEnable(tap: tap, enable: true)
        } else {
            stop()
            start()
        }
    }

    @discardableResult
    func start() -> Bool {
        guard tap == nil else { return true }
        let systemDefined = CGEventMask(1 << NX_SYSDEFINED)
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: systemDefined, callback: mediaKeyCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }
        self.tap = tap
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
    }

    /// Whether to swallow the event.
    fileprivate func shouldConsume(_ type: CGEventType, _ press: MediaKeyPress?) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            Logger(subsystem: "io.github.uzair166.MonitorDockBrightness", category: "keys").info("event tap was disabled by macOS; re-enabling")
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        guard let press else { return false }
        if press.isRelease { return heldKeys.remove(press.key) != nil }
        guard handle(press.key, press.modifiers) else { return false }
        heldKeys.insert(press.key)
        return true
    }
}

private let mediaKeyCallback: CGEventTapCallBack = { _, type, event, userInfo in
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let tap = Unmanaged<MediaKeyTap>.fromOpaque(userInfo).takeUnretainedValue()
    let press = MediaKeyPress(event)
    let consume = MainActor.assumeIsolated { tap.shouldConsume(type, press) }
    return consume ? nil : Unmanaged.passUnretained(event)
}

/// A decoded NX_SYSDEFINED aux-control event (subtype 8): key code in the high 16 bits of data1, and
/// 0xA (down) or 0xB (up) in bits 8–15.
struct MediaKeyPress: Sendable {
    let key: MediaKey
    let modifiers: KeyModifiers
    let isRelease: Bool

    init?(_ event: CGEvent) {
        guard let ns = NSEvent(cgEvent: event), ns.type == .systemDefined, ns.subtype.rawValue == 8 else { return nil }
        let code = (ns.data1 & 0xFFFF_0000) >> 16
        let state = (ns.data1 & 0xFF00) >> 8
        switch Int32(code) {
        case NX_KEYTYPE_BRIGHTNESS_UP: key = .brightnessUp
        case NX_KEYTYPE_BRIGHTNESS_DOWN: key = .brightnessDown
        case NX_KEYTYPE_SOUND_UP: key = .volumeUp
        case NX_KEYTYPE_SOUND_DOWN: key = .volumeDown
        case NX_KEYTYPE_MUTE: key = .mute
        default: return nil
        }
        isRelease = state == 0xB
        var modifiers: KeyModifiers = []
        if ns.modifierFlags.contains(.shift) { modifiers.insert(.shift) }
        if ns.modifierFlags.contains(.option) { modifiers.insert(.option) }
        if ns.modifierFlags.contains(.control) { modifiers.insert(.control) }
        self.modifiers = modifiers
    }
}
