import SwiftUI

struct PopoverView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Displays")
                .padding(14)
            Divider()
            PopoverFooter()
        }
        .frame(width: 300)
    }
}

struct PopoverFooter: View {
    var body: some View {
        HStack {
            SettingsLink { Text("Settings…") }
                .buttonStyle(.borderless)
            Spacer()
            Button("Quit") { NSApplication.shared.terminate(nil) }
                .buttonStyle(.borderless)
                .keyboardShortcut("q")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}
