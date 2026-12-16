/// One write in flight per monitor; while it runs, only the newest value per feature waits (ARCHITECTURE D6).
/// A slider emitting 60 values a second then costs one write per bus round trip, and the monitor always ends
/// on the last value asked for.
public struct WriteCoalescer: Sendable {
    public enum Action: Equatable, Sendable {
        case send(VCPCode, UInt16)
        case wait
        case idle
    }

    private var inFlight: (code: VCPCode, value: UInt16)?
    private var pending: [(code: VCPCode, value: UInt16)] = []

    public init() {}

    public mutating func submit(_ code: VCPCode, _ value: UInt16) -> Action {
        guard let current = inFlight else {
            inFlight = (code, value)
            return .send(code, value)
        }
        let alreadyWriting = current.code == code && current.value == value
        if let index = pending.firstIndex(where: { $0.code == code }) {
            if alreadyWriting { pending.remove(at: index) } else { pending[index].value = value }
        } else if !alreadyWriting {
            pending.append((code, value))
        }
        return .wait
    }

    public mutating func finished() -> Action {
        guard !pending.isEmpty else {
            inFlight = nil
            return .idle
        }
        let next = pending.removeFirst()
        inFlight = next
        return .send(next.code, next.value)
    }
}
