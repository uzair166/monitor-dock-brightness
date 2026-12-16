import os

/// The `doctor` report as text, for "Copy Diagnostics".
public enum Diagnostics {
    public static func report(catalog: any DisplayCatalog = SystemDisplayCatalog()) -> String {
        let lines = OSAllocatedUnfairLock(initialState: [String]())
        _ = CLIRunner(catalog: catalog, version: BuildInfo.version) { line in lines.withLock { $0.append(line) } }
            .run(["doctor"])
        return lines.withLock { $0.joined(separator: "\n") }
    }
}
