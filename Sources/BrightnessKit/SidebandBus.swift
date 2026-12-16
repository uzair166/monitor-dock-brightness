/// The hub's sideband mailbox (DPCD DOWN_REQ / DOWN_REP and the reply-ready flag). This is the only DPCD
/// access the app has: nothing else on the hub can be written through it.
public protocol SidebandBus: Sendable {
    /// Writes one request chunk into the hub's DOWN_REQ window.
    func send(_ frame: [UInt8]) throws(BusError)
    /// Whether a reply chunk is waiting in the DOWN_REP window.
    func replyReady() throws(BusError) -> Bool
    /// The 48-byte DOWN_REP window.
    func readReply() throws(BusError) -> [UInt8]
    /// Releases the current reply chunk so the hub can deliver the next one.
    func acknowledgeReply() throws(BusError)
}

public enum BusError: Error, Equatable, Sendable {
    case io(code: Int32)
    case unavailable
}
