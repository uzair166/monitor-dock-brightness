import AppKit
import BrightnessCore
import SwiftUI

/// The capsule shown when a key changes a monitor (DESIGN T19): top-right of that screen, never takes focus
/// or clicks, fades out shortly after the last change.
@MainActor
final class LevelHUD {
    private static let size = NSSize(width: 220, height: 44)
    private static let visibleFor: TimeInterval = 1.2
    private static let margin: CGFloat = 12

    private let panel: NSPanel
    private let state = HUDState()
    private var hideWork: DispatchWorkItem?

    init() {
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: Self.size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = NSHostingView(rootView: HUDView(state: state))
    }

    func show(_ code: VCPCode, level: Double, on display: CGDirectDisplayID) {
        state.code = code
        state.level = level
        guard let screen = NSScreen.screens.first(where: {
            $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID == display
        }) else { return }
        let area = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: area.maxX - Self.size.width - Self.margin,
                                     y: area.maxY - Self.size.height - Self.margin))
        if !panel.isVisible {
            panel.alphaValue = 0
            panel.orderFrontRegardless()
        }
        NSAnimationContext.runAnimationGroup { $0.duration = 0.12; panel.animator().alphaValue = 1 }
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.fadeOut() }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.visibleFor, execute: work)
    }

    private func fadeOut() {
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.3; panel.animator().alphaValue = 0 },
                                             completionHandler: { [panel] in
                                                 MainActor.assumeIsolated { if panel.alphaValue == 0 { panel.orderOut(nil) } }
                                             })
    }
}

@MainActor
@Observable
final class HUDState {
    var code: VCPCode = .brightness
    var level: Double = 0
}

private struct HUDView: View {
    let state: HUDState

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 15, weight: .medium)).frame(width: 20)
            GeometryReader { geometry in
                let width = geometry.size.width
                let isBrightness = state.code == .brightness
                let filled = width * (isBrightness ? Dimming.barPosition(level: state.level) : state.level / 100)
                let night = isBrightness ? width * Dimming.nightZone : 0
                ZStack(alignment: .leading) {
                    Rectangle().fill(.primary.opacity(0.15))
                    Rectangle().fill(.primary.opacity(0.5)).frame(width: min(filled, night))
                    Rectangle().fill(.primary).frame(width: max(filled - night, 0)).offset(x: night)
                    if isBrightness {
                        Rectangle().fill(.background.opacity(0.6)).frame(width: 1.5).offset(x: night - 0.75)
                    }
                }
                .clipShape(Capsule())
            }
            .frame(height: 6)
            .animation(.easeOut(duration: 0.12), value: state.level)
        }
        .padding(.horizontal, 16)
        .frame(width: 220, height: 44)
        .background(.regularMaterial, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(state.code == .volume ? "Volume" : "Brightness") \(Int(state.level)) percent")
    }

    private var icon: String {
        switch state.code {
        case .volume: state.level == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill"
        default: state.level < 0 ? "moon.fill" : "sun.max.fill"
        }
    }
}
