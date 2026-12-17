import BrightnessCore
import Dispatch
import Foundation
import os

private let log = Logger(subsystem: "io.github.uzair166.MonitorDockBrightness", category: "ddc")

public protocol MonitorChannel: Sendable {
    func read(_ code: VCPCode) throws(TunnelError) -> VCPValue
    func write(_ code: VCPCode, _ value: UInt16) throws(TunnelError)
}

extension MonitorLink: MonitorChannel {}

public protocol MonitorClock: Sendable {
    var now: ContinuousClock.Instant { get }
    func sleep(for duration: Duration)
}

public struct SystemMonitorClock: MonitorClock {
    public init() {}
    public var now: ContinuousClock.Instant { .now }
    public func sleep(for duration: Duration) {
        let (seconds, attoseconds) = duration.components
        usleep(UInt32(seconds * 1_000_000 + attoseconds / 1_000_000_000_000))
    }
}

/// Talks to one monitor. Hardware calls run on a private serial queue, so callers (the UI) never block;
/// writes are coalesced so only the newest value per feature is sent once the bus frees up.
public final class MonitorController: Sendable {
    private let channel: any MonitorChannel
    private let queue: DispatchQueue
    private let coalescer = OSAllocatedUnfairLock(initialState: WriteCoalescer())
    private let clock: any MonitorClock
    private let lastMessage = OSAllocatedUnfairLock<ContinuousClock.Instant?>(initialState: nil)
    private let onWriteFailure: @Sendable (VCPCode, TunnelError) -> Void

    public init(channel: any MonitorChannel, label: String = "monitor", clock: any MonitorClock = SystemMonitorClock(),
                onWriteFailure: @escaping @Sendable (VCPCode, TunnelError) -> Void = { _, _ in }) {
        self.channel = channel
        self.clock = clock
        queue = DispatchQueue(label: "monitor-dock-brightness.\(label)", qos: .userInitiated)
        self.onWriteFailure = onWriteFailure
    }

    /// Asks for a new value. Returns at once; the monitor gets the latest value asked for.
    public func set(_ code: VCPCode, _ value: UInt16) {
        let action = coalescer.withLock { $0.submit(code, value) }
        if case .send(let code, let value) = action { queue.async { self.drain(code, value) } }
    }

    public func read(_ code: VCPCode) async throws(TunnelError) -> VCPValue {
        let result: Result<VCPValue, TunnelError> = await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: self.paced { Result { () throws(TunnelError) in try self.channel.read(code) } })
            }
        }
        return try result.get()
    }

    /// Waits until every write asked for so far has been sent.
    public func settle() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            queue.async { continuation.resume() }
        }
    }

    /// Runs one DDC message, first waiting out the minimum gap since the previous one (queue only).
    private func paced<T>(_ message: () -> T) -> T {
        let wait = DDCTiming.wait(sinceLastMessage: lastMessage.withLock { $0 }.map { clock.now - $0 })
        if wait > .zero { clock.sleep(for: wait) }
        defer { lastMessage.withLock { $0 = clock.now } }
        return message()
    }

    private func drain(_ code: VCPCode, _ value: UInt16) {
        var next: WriteCoalescer.Action = .send(code, value)
        while case .send(let code, let value) = next {
            log.info("write VCP 0x\(String(code.rawValue, radix: 16), privacy: .public) = \(value, privacy: .public)")
            let result = paced { Result { () throws(TunnelError) in try channel.write(code, value) } }
            if case .failure(let error) = result { onWriteFailure(code, error) }
            next = coalescer.withLock { $0.finished() }
        }
    }
}
