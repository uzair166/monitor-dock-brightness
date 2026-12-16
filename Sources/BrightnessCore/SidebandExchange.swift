public enum ExchangeStep: Equatable, Sendable {
    case waiting
    /// A chunk was consumed; acknowledge it so the hub delivers the next one.
    case acknowledge
    case complete([UInt8])
    case failed(SidebandError)
}

/// Decides, from successive looks at the hub's reply window, when the reply to one request has arrived.
///
/// Neither signal the hub gives is reliable on its own (ARCHITECTURE D10): the DOWN_REP window keeps its last
/// contents after acknowledgement, and the reply-ready flag can be cleared by macOS before we see it. A chunk
/// is accepted when it is new (the flag is up, or the window changed since we last consumed it), decodes with
/// valid checksums, carries our sequence bit, and answers this kind of request.
public struct SidebandExchange: Sendable {
    public let frame: [UInt8]
    private let request: SidebandRequest
    private let sequence: SequenceBit
    private var lastSeen: [UInt8]
    private var assembler = SidebandReplyAssembler()
    private var started = false

    public init(request: SidebandRequest, sequence: SequenceBit, windowBeforeSending: [UInt8]) {
        self.request = request
        self.sequence = sequence
        frame = request.frame(sequence: sequence)
        lastSeen = windowBeforeSending
    }

    public mutating func observe(ready: Bool, window: [UInt8]) -> ExchangeStep {
        guard ready || window != lastSeen,
              let chunk = SidebandFrame.decodeChunk(window), chunk.sequence == sequence,
              chunk.starts != started,
              started || request.answers(replyType: chunk.body.first)
        else { return .waiting }
        lastSeen = window
        started = true
        switch assembler.add(window) {
        case .needMore: return .acknowledge
        case .complete(let body): return .complete(body)
        case .failed(let error): return .failed(error)
        }
    }
}
