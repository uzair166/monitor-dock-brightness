import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusBar: StatusBarController?

    func applicationWillFinishLaunching(_ notification: Notification) {
        // A menu bar utility shouldn't reopen windows every time it starts.
        UserDefaults.standard.set(false, forKey: "NSQuitAlwaysKeepsWindows")
    }

    func applicationShouldSaveApplicationState(_ app: NSApplication) -> Bool { false }
    func applicationShouldRestoreApplicationState(_ app: NSApplication) -> Bool { false }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusBar = StatusBarController()
        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: "hasLaunchedBefore") {
            defaults.set(true, forKey: "hasLaunchedBefore")
            // First launch from Finder: show where the app lives once the menu bar has placed its icon.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.statusBar?.showPopover() }
        }
    }

    /// Opening the app again (Finder, Spotlight) shows the popover, or Settings if the icon is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if UserDefaults.standard.bool(forKey: "hideMenuBarIcon") {
            SettingsWindow.shared.show()
        } else {
            statusBar?.showPopover()
        }
        return false
    }
}

/// The Settings window, created on first use and reused.
@MainActor
final class SettingsWindow {
    static let shared = SettingsWindow()
    private var window: NSWindow?

    func show() {
        if window == nil {
            let hosting = NSHostingController(rootView: SettingsView())
            let window = NSWindow(contentViewController: hosting)
            window.title = "Monitor Dock Brightness Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
