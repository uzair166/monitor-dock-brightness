import AppKit
import BrightnessKit

/// Re-probes routes when displays come and go, and after the Mac or its screens wake. Bursts of events
/// (plugging in a dock produces several) collapse into one re-probe.
@MainActor
final class DisplayChanges {
    private static let settleAfterReconfiguration: TimeInterval = 1.0
    private static let settleAfterWake: TimeInterval = 3.0

    private let model: DisplaysModel
    var onChange: (() -> Void)?
    private var pending: DispatchWorkItem?
    private var observers: [NSObjectProtocol] = []

    init(model: DisplaysModel) {
        self.model = model
        CGDisplayRegisterReconfigurationCallback(displayReconfigured, Unmanaged.passUnretained(self).toOpaque())
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.reprobe(after: Self.settleAfterWake) }
            })
        }
    }

    fileprivate func reprobe(after delay: TimeInterval) {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.onChange?()
            Task { await self.model.refresh(reprobe: true) }
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    fileprivate static var reconfigurationDelay: TimeInterval { settleAfterReconfiguration }
}

private let displayReconfigured: CGDisplayReconfigurationCallBack = { _, flags, userInfo in
    guard let userInfo, !flags.contains(.beginConfigurationFlag) else { return }
    let changes = Unmanaged<DisplayChanges>.fromOpaque(userInfo).takeUnretainedValue()
    DispatchQueue.main.async {
        MainActor.assumeIsolated { changes.reprobe(after: DisplayChanges.reconfigurationDelay) }
    }
}
