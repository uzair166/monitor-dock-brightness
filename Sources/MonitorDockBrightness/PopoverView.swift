import BrightnessCore
import BrightnessKit
import SwiftUI

struct PopoverView: View {
    let model: DisplaysModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(model.rows) { row in
                    DisplayRowView(row: row, model: model)
                }
                if model.rows.isEmpty {
                    Text("Looking for displays…").foregroundStyle(.secondary)
                }
            }
            .padding(14)
            Divider()
            PopoverFooter()
        }
        .frame(width: 300)
        .task { await model.refresh() }
    }
}

struct DisplayRowView: View {
    let row: DisplayRow
    let model: DisplaysModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(row.name).font(.headline)
                Spacer()
                if let route = row.route {
                    Text(route.label).font(.caption).foregroundStyle(.secondary)
                }
            }
            switch row.state {
            case .reading:
                BrightnessSlider(value: .constant(0), name: row.name).disabled(true).redacted(reason: .placeholder)
            case .ready(let brightness):
                BrightnessSlider(value: Binding(get: { brightness }, set: { model.setBrightness($0, for: row.id) }),
                                 name: row.name)
            case .lost:
                Notice(text: "The monitor stopped answering.", action: "Try Again") {
                    Task { await model.refresh(reprobe: true) }
                }
            case .unreachable(let reason):
                switch reason {
                case .builtIn:
                    Text("Use the keyboard or Control Center.").font(.callout).foregroundStyle(.secondary)
                case .noAnswer:
                    Notice(text: "The monitor didn't answer. Turn on DDC/CI in its menu, then try again.",
                           action: "Try Again") { Task { await model.refresh(reprobe: true) } }
                case .noChannel:
                    Text("macOS can't send settings to this display (DisplayLink, AirPlay or Sidecar).")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct BrightnessSlider: View {
    @Binding var value: Double
    let name: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "sun.min").foregroundStyle(.secondary).accessibilityHidden(true)
            Slider(value: $value, in: 0...100)
                .controlSize(.small)
                .accessibilityLabel("\(name) brightness")
                .accessibilityValue("\(Int(value.rounded())) percent")
            Image(systemName: "sun.max").foregroundStyle(.secondary).accessibilityHidden(true)
            Text("\(Int(value.rounded()))%")
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 38, alignment: .trailing)
                .accessibilityHidden(true)
        }
    }
}

struct Notice: View {
    let text: String
    let action: String
    let perform: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button(action, action: perform).controlSize(.small)
        }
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

extension Route {
    var label: String {
        switch self {
        case .direct: "Direct"
        case .hub: "Via dock"
        }
    }
}
