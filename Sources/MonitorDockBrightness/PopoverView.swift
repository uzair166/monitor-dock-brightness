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
                FeatureSlider(value: .constant(0), label: "\(row.name) brightness", low: "sun.min", high: "sun.max")
                    .disabled(true).redacted(reason: .placeholder)
            case .ready(let brightness):
                FeatureSlider(value: Binding(get: { brightness }, set: { model.setBrightness($0, for: row.id) }),
                              label: "\(row.name) brightness", low: brightness < 0 ? "moon.fill" : "sun.min",
                              high: "sun.max", trackPosition: (Dimming.barPosition(level:), Dimming.level(barPosition:)))
                ExtrasDisclosure(row: row, model: model)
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

struct ExtrasDisclosure: View {
    let row: DisplayRow
    let model: DisplaysModel
    @AppStorage("showExtras") private var expanded = false

    var body: some View {
        DisclosureGroup("Contrast & Volume", isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 8) {
                switch row.extras {
                case nil:
                    ProgressView().controlSize(.small)
                case let extras? where extras.isEmpty:
                    Text("This monitor doesn't report contrast or volume.").font(.callout).foregroundStyle(.secondary)
                case let extras?:
                    ForEach(extras, id: \.code) { feature in
                        FeatureSlider(value: Binding(get: { feature.percent }, set: { model.set(feature.code, $0, for: row.id) }),
                                      label: "\(row.name) \(feature.code.title.lowercased())",
                                      low: feature.code.symbols.low, high: feature.code.symbols.high)
                    }
                }
            }
            .padding(.top, 6)
        }
        .font(.callout)
        .task(id: expanded) { if expanded && row.extras == nil { await model.loadExtras(for: row.id) } }
    }
}

struct FeatureSlider: View {
    @Binding var value: Double
    let label: String
    let low: String
    let high: String
    /// Maps the value to and from a 0…1 track position (brightness gives its left quarter to dimming).
    var trackPosition: ((Double) -> Double, (Double) -> Double)? = nil

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: low).foregroundStyle(.secondary).frame(width: 16).accessibilityHidden(true)
            Slider(value: trackPosition.map { map in
                Binding(get: { map.0(value) }, set: { value = map.1($0) })
            } ?? Binding(get: { value / 100 }, set: { value = $0 * 100 }), in: 0...1)
                .controlSize(.small)
                .accessibilityLabel(label)
                .accessibilityValue(value < 0 ? "dimmed below minimum, \(Int(-value.rounded())) percent" : "\(Int(value.rounded())) percent")
            Image(systemName: high).foregroundStyle(.secondary).frame(width: 16).accessibilityHidden(true)
            Text(value < 0 ? "−\(Int(-value.rounded()))%" : "\(Int(value.rounded()))%")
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
            Button("Settings…") { SettingsWindow.shared.show() }
                .buttonStyle(.borderless)
                .keyboardShortcut(",")
            Spacer()
            Button("Quit") { NSApplication.shared.terminate(nil) }
                .buttonStyle(.borderless)
                .keyboardShortcut("q")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

extension VCPCode {
    var title: String {
        switch self {
        case .contrast: "Contrast"
        case .volume: "Volume"
        default: "Brightness"
        }
    }

    var symbols: (low: String, high: String) {
        switch self {
        case .contrast: ("circle.lefthalf.filled", "circle.lefthalf.filled.inverse")
        case .volume: ("speaker.fill", "speaker.wave.3.fill")
        default: ("sun.min", "sun.max")
        }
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
