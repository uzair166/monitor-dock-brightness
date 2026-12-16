import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @AppStorage("hideMenuBarIcon") private var hideMenuBarIcon = false
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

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
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize()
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
