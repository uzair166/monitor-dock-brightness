import Dispatch
import Testing
import BrightnessCore
import BrightnessKit
import os

final class GatedChannel: MonitorChannel {
    private let gate = DispatchSemaphore(value: 0)
    private let log = OSAllocatedUnfairLock(initialState: [(VCPCode, UInt16)]())
    private let holding = OSAllocatedUnfairLock(initialState: true)
    let firstWriteStarted = DispatchSemaphore(value: 0)

    var writes: [UInt16] { log.withLock { $0.map(\.1) } }

    func untilFirstWriteStarts() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            DispatchQueue.global().async {
                self.firstWriteStarted.wait()
                continuation.resume()
            }
        }
    }

    func release() {
        holding.withLock { $0 = false }
        gate.signal()
    }

    func read(_ code: VCPCode) throws(TunnelError) -> VCPValue { VCPValue(current: 7, maximum: 50) }

    func write(_ code: VCPCode, _ value: UInt16) throws(TunnelError) {
        let isFirst = log.withLock { log in
            log.append((code, value))
            return log.count == 1
        }
        if isFirst {
            firstWriteStarted.signal()
            if holding.withLock({ $0 }) { gate.wait() }
        }
    }
}

@Suite struct MonitorControllerTests {
    @Test func aBurstOfValuesSendsOnlyTheFirstAndTheLast() async {
        let channel = GatedChannel()
        let controller = MonitorController(channel: channel, clock: RecordingClock())
        controller.set(.brightness, 1)
        await channel.untilFirstWriteStarts()
        for value in UInt16(2)...60 { controller.set(.brightness, value) }
        channel.release()
        await controller.settle()
        #expect(channel.writes == [1, 60])
    }

    @Test func setNeverBlocksTheCallerWhileTheBusIsBusy() {
        let channel = GatedChannel()
        let controller = MonitorController(channel: channel, clock: RecordingClock())
        controller.set(.brightness, 1)
        channel.firstWriteStarted.wait()
        let clock = ContinuousClock()
        let elapsed = clock.measure { for value in UInt16(2)...1000 { controller.set(.brightness, value) } }
        channel.release()
        #expect(elapsed < .milliseconds(50), "999 calls took \(elapsed)")
    }

    @Test func readsGoThroughTheChannel() async throws {
        let controller = MonitorController(channel: GatedChannel(), clock: RecordingClock())
        #expect(try await controller.read(.brightness) == VCPValue(current: 7, maximum: 50))
    }
}

final class RecordingClock: MonitorClock, @unchecked Sendable {
    private let state = OSAllocatedUnfairLock(initialState: (now: ContinuousClock.now, sleeps: [Duration]()))
    var sleeps: [Duration] { state.withLock { $0.sleeps } }
    var now: ContinuousClock.Instant { state.withLock { $0.now } }
    func advance(_ duration: Duration) { state.withLock { $0.now += duration } }
    func sleep(for duration: Duration) {
        state.withLock {
            $0.sleeps.append(duration)
            $0.now += duration
        }
    }
}

final class InstantChannel: MonitorChannel {
    let clock: RecordingClock
    private let log = OSAllocatedUnfairLock(initialState: [ContinuousClock.Instant]())
    init(clock: RecordingClock) { self.clock = clock }
    var times: [ContinuousClock.Instant] { log.withLock { $0 } }
    func read(_ code: VCPCode) throws(TunnelError) -> VCPValue {
        log.withLock { $0.append(clock.now) }
        return VCPValue(current: 1, maximum: 2)
    }
    func write(_ code: VCPCode, _ value: UInt16) throws(TunnelError) {
        log.withLock { $0.append(clock.now) }
    }
}

extension MonitorControllerTests {
    @Test func spacesConsecutiveDDCMessagesByTheMinimumGap() async throws {
        let clock = RecordingClock()
        let channel = InstantChannel(clock: clock)
        let controller = MonitorController(channel: channel, clock: clock)
        controller.set(.brightness, 1)
        controller.set(.contrast, 2)
        _ = try await controller.read(.brightness)
        await controller.settle()
        let gaps = zip(channel.times.dropFirst(), channel.times).map { $0 - $1 }
        #expect(gaps.count == 2)
        #expect(gaps.allSatisfy { $0 >= DDCTiming.minimumGap }, "\(gaps)")
    }

    @Test func doesNotWaitWhenTheLastMessageWasLongAgo() async throws {
        let clock = RecordingClock()
        let controller = MonitorController(channel: InstantChannel(clock: clock), clock: clock)
        controller.set(.brightness, 1)
        await controller.settle()
        clock.advance(.seconds(1))
        controller.set(.brightness, 2)
        await controller.settle()
        #expect(clock.sleeps.isEmpty)
    }
}
