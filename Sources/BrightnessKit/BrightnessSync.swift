import CoreGraphics
import Darwin
import os

/// The Mac's own (built-in display) brightness, 0–1, with change notifications.
public protocol MacBrightnessSource: Sendable {
    func current() -> Double?
    /// Starts calling `onChange` with each new level. False if the system can't report changes.
    func observe(_ onChange: @escaping @Sendable (Double) -> Void) -> Bool
    func stop()
}

/// "Match the Mac's brightness": every external monitor follows the built-in display's brightness, as the
/// same percentage. Changes are pushed by macOS (no polling); bursts from auto-brightness are absorbed by
/// each monitor's coalescing queue.
@MainActor
public final class BrightnessSync {
    private let model: DisplaysModel
    private let source: any MacBrightnessSource

    public init(model: DisplaysModel, source: any MacBrightnessSource) {
        self.model = model
        self.source = source
    }

    @discardableResult
    public func start() -> Bool {
        guard source.observe({ [weak self] level in
            Task { @MainActor in self?.apply(level) }
        }) else { return false }
        if let level = source.current() { apply(level) }
        return true
    }

    public func stop() { source.stop() }

    public nonisolated static func percent(fromMac level: Double) -> Double {
        min(max(level, 0), 1) * 100
    }

    private func apply(_ level: Double) {
        for display in model.controllableDisplays {
            model.set(.brightness, Self.percent(fromMac: level), for: display)
        }
    }
}

/// The built-in display's brightness through the private DisplayServices framework, resolved at runtime and
/// absent (not crashing) if a future macOS removes it (ARCHITECTURE D3, D13).
public final class DisplayServicesBrightness: MacBrightnessSource, @unchecked Sendable {
    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Callback = @convention(c) (CFNotificationCenter?, UnsafeMutableRawPointer?, CFNotificationName?,
                                                 UnsafeRawPointer?, CFDictionary?) -> Void
    private typealias Register = @convention(c) (CGDirectDisplayID, UnsafeRawPointer?, Callback) -> Int32

    private let get: Get
    private let register: Register
    private let unregister: Register
    private let display: CGDirectDisplayID
    private static let handler = OSAllocatedUnfairLock<(@Sendable (Double) -> Void)?>(initialState: nil)

    public init?() {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW),
              let get = dlsym(handle, "DisplayServicesGetBrightness"),
              let register = dlsym(handle, "DisplayServicesRegisterForBrightnessChangeNotifications"),
              let unregister = dlsym(handle, "DisplayServicesUnregisterForBrightnessChangeNotifications"),
              let display = Self.builtInDisplay() else { return nil }
        self.get = unsafeBitCast(get, to: Get.self)
        self.register = unsafeBitCast(register, to: Register.self)
        self.unregister = unsafeBitCast(unregister, to: Register.self)
        self.display = display
    }

    public func current() -> Double? {
        var level: Float = 0
        return get(display, &level) == 0 ? Double(level) : nil
    }

    public func observe(_ onChange: @escaping @Sendable (Double) -> Void) -> Bool {
        Self.handler.withLock { $0 = onChange }
        return register(display, nil, Self.callback) == 0
    }

    public func stop() {
        _ = unregister(display, nil, Self.callback)
        Self.handler.withLock { $0 = nil }
    }

    private static let callback: Callback = { _, _, _, _, userInfo in
        guard let info = userInfo as? [String: Any], let value = info["value"] as? Double else { return }
        handler.withLock { $0 }?(value)
    }

    private static func builtInDisplay() -> CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &ids, &count) == .success else { return nil }
        return ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }
}
