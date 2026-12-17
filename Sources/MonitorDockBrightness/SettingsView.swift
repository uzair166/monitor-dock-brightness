import ApplicationServices
import Combine
import ServiceManagement
import BrightnessKit
import SwiftUI

struct SettingsView: View {
    @AppStorage("hideMenuBarIcon") private var hideMenuBarIcon = false
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    @AppStorage("brightnessKeys") private var brightnessKeys = false
    @AppStorage("volumeKeys") private var volumeKeys = false
    @AppStorage("matchMacBrightness") private var matchMacBrightness = false
    private let canMatch = DisplayServicesBrightness() != nil
    @State private var trusted = AXIsProcessTrusted()
    @State private var copied = false
    private let trustCheck = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            Section("General") {
                Toggle("Open at login", isOn: $opensAtLogin)
                    .onChange(of: opensAtLogin) { _, enabled in setOpensAtLogin(enabled) }
                if let loginError {
                    Text(loginError).font(.callout).foregroundStyle(.secondary)
                }
                Toggle("Show in menu bar", isOn: Binding(get: { !hideMenuBarIcon }, set: { hideMenuBarIcon = !$0 }))
                if hideMenuBarIcon {
                    Text("Open Monitor Dock Brightness again to get back here.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            Section("Brightness") {
                Toggle("Match the Mac's brightness", isOn: $matchMacBrightness).disabled(!canMatch)
                Text(canMatch
                     ? "External monitors follow the built-in display: keys, Control Center and auto-brightness."
                     : "Needs a Mac with a built-in display.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section("Keyboard") {
                Toggle("Brightness keys control the display under the pointer", isOn: $brightnessKeys)
                Toggle("Volume keys control the monitor's speakers when sound plays through it", isOn: $volumeKeys)
                if (brightnessKeys || volumeKeys) && !trusted {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Allow Monitor Dock Brightness in Privacy & Security › Accessibility so it can see the brightness keys.")
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        Button("Open Accessibility Settings") {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                        }
                        .controlSize(.small)
                    }
                } else {
                    Text("⌥⇧ for finer steps · ⌃ to change every external display")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            Section("About") {
                LabeledContent("Version", value: BuildInfo.version)
                Link("Project on GitHub", destination: URL(string: "https://github.com/uzair166/monitor-dock-brightness")!)
                HStack {
                    Button("Copy Diagnostics") { copyDiagnostics() }
                    if copied { Text("Copied").font(.callout).foregroundStyle(.secondary) }
                }
                Text("Paste this into a GitHub issue if a monitor doesn't work. It has no serial numbers.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onReceive(trustCheck) { _ in trusted = AXIsProcessTrusted() }
        .frame(width: 420)
        .fixedSize()
    }

    private func copyDiagnostics() {
        Task.detached {
            let report = Diagnostics.report()
            await MainActor.run {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(report, forType: .string)
                copied = true
            }
        }
    }

    private func setOpensAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = "macOS didn't allow this: \(error.localizedDescription)"
            opensAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}
