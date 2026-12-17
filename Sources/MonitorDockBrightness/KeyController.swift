import AppKit
import BrightnessCore
import BrightnessKit
import os

private let log = Logger(subsystem: "io.github.uzair166.MonitorDockBrightness", category: "keys")

/// Connects the media keys to the display model: decides with `KeyRouting` and applies the result.
@MainActor
final class KeyController {
    static let brightnessKeysKey = "brightnessKeys"
    static let volumeKeysKey = "volumeKeys"

    private let model: DisplaysModel
    private var tap: MediaKeyTap?
    private var trustPoll: Timer?
    var onLevelChange: ((CGDirectDisplayID, VCPCode, Double) -> Void)?

    init(model: DisplaysModel) {
        self.model = model
    }

    private var brightnessKeysEnabled: Bool { UserDefaults.standard.bool(forKey: Self.brightnessKeysKey) }
    private var volumeKeysEnabled: Bool { UserDefaults.standard.bool(forKey: Self.volumeKeysKey) }

    /// Starts or stops listening to match the setting. If permission is missing, asks once and starts as
    /// soon as it is granted.
    func sync() {
        guard brightnessKeysEnabled || volumeKeysEnabled else {
            tap?.stop()
            tap = nil
            return
        }
        guard MediaKeyTap.isTrusted else {
            MediaKeyTap.requestTrust()
            waitForTrust()
            return
        }
        if tap == nil {
            tap = MediaKeyTap { [weak self] key, modifiers in self?.handle(key, modifiers) ?? false }
        }
        tap?.start()
    }

    /// Called after display changes and wake: the key listener must survive them.
    func ensureListening() {
        tap?.ensureRunning()
    }

    private func waitForTrust() {
        trustPoll?.invalidate()
        trustPoll = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, MediaKeyTap.isTrusted else { return }
                self.trustPoll?.invalidate()
                self.trustPoll = nil
                self.sync()
            }
        }
    }

    private func handle(_ key: MediaKey, _ modifiers: KeyModifiers) -> Bool {
        let audioMonitor = volumeKeysEnabled
            ? AudioRouting.monitor(output: SystemAudio.defaultOutput(), displays: model.controllableDisplayNames)
            : nil
        let context = KeyContext(brightnessKeysEnabled: brightnessKeysEnabled, volumeKeysEnabled: volumeKeysEnabled,
                                 pointerDisplay: Self.displayUnderPointer(),
                                 controllableDisplays: model.controllableDisplays, audioMonitor: audioMonitor)
        let decision = KeyRouting.decide(key, modifiers: modifiers, context: context)
        log.info("key \(String(describing: key), privacy: .public) pointer \(String(describing: context.pointerDisplay), privacy: .public) controllable \(context.controllableDisplays.sorted(), privacy: .public) -> \(String(describing: decision), privacy: .public)")
        switch decision {
        case .passThrough:
            return false
        case .adjust(let code, let percent, let displays):
            Task {
                let levels = await model.adjust(code, by: percent, displays: displays)
                for (display, level) in levels { onLevelChange?(display, code, level) }
            }
            return true
        case .toggleMute(let display):
            Task {
                guard let muted = await model.toggleMute(display) else { return }
                let level = muted ? 0 : await model.level(of: .volume, for: display) ?? 0
                onLevelChange?(display, .volume, level)
            }
            return true
        }
    }

    static func displayUnderPointer() -> CGDirectDisplayID? {
        let point = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) }
        return screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }
}
