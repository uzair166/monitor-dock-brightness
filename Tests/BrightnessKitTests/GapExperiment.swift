import Foundation
import Testing
import BrightnessCore
import BrightnessKit

@Suite(.enabled(if: ProcessInfo.processInfo.environment["MDB_EXPERIMENT"] == "1"), .serialized)
struct GapExperiment {
    @Test func measureDroppedWritesByGap() throws {
        let external = try #require(SystemDisplayCatalog().displays().first { !$0.isBuiltIn })
        let link = try MonitorLink.probe(external).get()
        let original = try link.read(.brightness).current
        for gapMs in [90, 100] {
            var wrong = 0
            for trial in 0..<20 {
                let values: [UInt16] = (0..<6).map { UInt16(10 + trial + $0 * 4) }
                for value in values {
                    try link.write(.brightness, value)
                    usleep(UInt32(gapMs * 1000))
                }
                let final = try link.read(.brightness).current
                if final != values.last { wrong += 1 }
                usleep(100_000)
            }
            print("gap \(gapMs) ms: \(wrong)/20 sequences ended on the wrong value")
        }
        try link.write(.brightness, original)
    }
}
