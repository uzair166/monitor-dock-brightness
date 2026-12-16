/// Minimum gap between DDC/CI messages to one monitor. DDC/CI 1.1 says 50 ms, but monitors are slower in
/// practice. Measured on a Samsung S65VC behind a dock (sequences of 6 writes ending on the wrong value):
/// 50 ms 6/8, 55 ms 8/12, 60–70 ms 3–4/12, 75 ms 0/8, 90 ms 0/20, 100 ms 0/20. The writes are acknowledged
/// but silently dropped, so a drag could end on the wrong value. 100 ms leaves margin over the observed limit.
/// `Tests/BrightnessKitTests/GapExperiment.swift` reruns the measurement (MDB_EXPERIMENT=1).
public enum DDCTiming {
    public static let minimumGap = Duration.milliseconds(100)

    public static func wait(sinceLastMessage elapsed: Duration?) -> Duration {
        guard let elapsed, elapsed < minimumGap else { return .zero }
        return minimumGap - elapsed
    }
}
