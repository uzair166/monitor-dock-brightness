import BrightnessCore
import BrightnessKit
import os

/// A directly connected monitor's DDC channel. `blocked` models a hub that drops DDC/CI (writes fail).
public final class SimulatedI2C: I2CBus {
    public let monitor: SimulatedMonitor
    private let blocked: Bool

    public init(monitor: SimulatedMonitor, blocked: Bool = false) {
        self.monitor = monitor
        self.blocked = blocked
    }

    public func write(_ message: DDCMessage) throws(BusError) {
        if blocked { throw .io(code: -536_870_212) }
        monitor.receive(message.bytes)
    }

    public func read(count: Int) throws(BusError) -> [UInt8] {
        if blocked { throw .io(code: -536_870_212) }
        return monitor.read(count: count)
    }
}

public struct NoPause: Pause {
    public init() {}
    public func pause(microseconds: UInt32) {}
}

/// A clock where sleeping takes no time, for tests that go through `MonitorController` pacing.
public final class InstantClock: MonitorClock, @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock(initialState: ContinuousClock.now)
    public init() {}
    public var now: ContinuousClock.Instant { lock.withLock { $0 } }
    public func sleep(for duration: Duration) { lock.withLock { $0 += duration } }
}
