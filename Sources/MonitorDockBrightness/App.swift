import AppKit
import SwiftUI

@main
struct MonitorDockBrightnessApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            SettingsView()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusBar: StatusBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusBar = StatusBarController()
    }

    /// Reopening the app (Finder, Spotlight) when the menu bar icon is hidden brings Settings forward.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !UserDefaults.standard.bool(forKey: "hideMenuBarIcon") {
            statusBar?.showPopover()
        } else {
            NSApp.activate()
            NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        }
        return false
    }
}
