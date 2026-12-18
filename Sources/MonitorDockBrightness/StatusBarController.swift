import AppKit
import BrightnessKit
import SwiftUI

/// Owns the menu bar item and its popover (ARCHITECTURE D11: AppKit status item, SwiftUI content).
@MainActor
final class StatusBarController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()
    private var visibility: NSKeyValueObservation?
    let model = DisplaysModel(catalog: SystemDisplayCatalog(), dimmer: GammaDimmer())
    private(set) lazy var keys = KeyController(model: model)
    private let hud = LevelHUD()
    private lazy var displayChanges = DisplayChanges(model: model)
    private lazy var sync = DisplayServicesBrightness().map { BrightnessSync(model: model, source: $0) }
    private var keySettings: [NSKeyValueObservation] = []

    override init() {
        super.init()
        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = NSHostingController(rootView: PopoverView(model: model))
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "sun.max", accessibilityDescription: "Monitor Dock Brightness")
            button.target = self
            button.action = #selector(toggle)
        }
        keySettings = [
            UserDefaults.standard.observe(\.brightnessKeys, options: [.initial, .new]) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.keys.sync() }
            },
            UserDefaults.standard.observe(\.volumeKeys, options: [.new]) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.keys.sync() }
            },
            UserDefaults.standard.observe(\.matchMacBrightness, options: [.new]) { [weak self] _, change in
                MainActor.assumeIsolated { self?.applySyncSetting(change.newValue ?? false) }
            },
        ]
        keys.onLevelChange = { [hud] display, code, level in hud.show(code, level: level, on: display) }
        displayChanges.onChange = { [weak self] in self?.keys.ensureListening() }
        Task {
            await model.refresh()
            applySyncSetting(UserDefaults.standard.matchMacBrightness)
        }
        visibility = UserDefaults.standard.observe(\.hideMenuBarIcon, options: [.initial, .new]) { [weak self] _, change in
            MainActor.assumeIsolated { self?.item.isVisible = !(change.newValue ?? false) }
        }
    }

    private func applySyncSetting(_ enabled: Bool) {
        if enabled { sync?.start() } else { sync?.stop() }
    }

    @objc private func toggle() {
        popover.isShown ? popover.performClose(nil) : showPopover()
    }

    func showPopover() {
        guard let button = item.button else { return }
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }
}

extension UserDefaults {
    @objc dynamic var hideMenuBarIcon: Bool { bool(forKey: "hideMenuBarIcon") }
    @objc dynamic var brightnessKeys: Bool { bool(forKey: "brightnessKeys") }
    @objc dynamic var volumeKeys: Bool { bool(forKey: "volumeKeys") }
    @objc dynamic var matchMacBrightness: Bool { bool(forKey: "matchMacBrightness") }
}
