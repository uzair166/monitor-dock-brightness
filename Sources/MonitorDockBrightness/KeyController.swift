import AppKit
import BrightnessCore
import BrightnessKit

/// Connects the media keys to the display model: decides with `KeyRouting` and applies the result.
@MainActor
final class KeyController {
    static let brightnessKeysKey = "brightnessKeys"

    private let model: DisplaysModel
    private var tap: MediaKeyTap?
    private var trustPoll: Timer?
    var onLevelChange: ((CGDirectDisplayID, VCPCode, Double) -> Void)?

    init(model: DisplaysModel) {
        self.model = model
    }

    private var brightnessKeysEnabled: Bool { UserDefaults.standard.bool(forKey: Self.brightnessKeysKey) }

    /// Starts or stops listening to match the setting. If permission is missing, asks once and starts as
    /// soon as it is granted.
    func sync() {
        guard brightnessKeysEnabled else {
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
        let context = KeyContext(brightnessKeysEnabled: brightnessKeysEnabled, volumeKeysEnabled: false,
                                 pointerDisplay: Self.displayUnderPointer(),
                                 controllableDisplays: model.controllableDisplays, audioMonitor: nil)
        switch KeyRouting.decide(key, modifiers: modifiers, context: context) {
        case .passThrough:
            return false
        case .adjust(let code, let percent, let displays):
            Task {
                let levels = await model.adjust(code, by: percent, displays: displays)
                for (display, level) in levels { onLevelChange?(display, code, level) }
            }
            return true
        case .toggleMute:
            return false
        }
    }

    static func displayUnderPointer() -> CGDirectDisplayID? {
        let point = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) }
        return screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }
}
