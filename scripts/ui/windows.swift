// Lists a process's on-screen windows: number, width, height, x, y. Usage: swift windows.swift <pid>
import CoreGraphics
let pid = Int32(CommandLine.arguments[1])!
let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
for window in list where (window["kCGWindowOwnerPID"] as? Int32) == pid {
    let bounds = window["kCGWindowBounds"] as? [String: Double] ?? [:]
    print(window["kCGWindowNumber"]!, Int(bounds["Width"] ?? 0), Int(bounds["Height"] ?? 0),
          Int(bounds["X"] ?? 0), Int(bounds["Y"] ?? 0))
}
