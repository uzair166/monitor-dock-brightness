// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MonitorDockBrightness",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "MonitorDockBrightness", targets: ["MonitorDockBrightness"]),
        .executable(name: "monitor-dock-brightness", targets: ["monitor-dock-brightness-cli"]),
    ],
    targets: [
        .target(name: "BrightnessCore"),
        .target(name: "BrightnessKit", dependencies: ["BrightnessCore"]),
        .target(name: "BrightnessTesting", dependencies: ["BrightnessCore", "BrightnessKit"]),
        .executableTarget(name: "MonitorDockBrightness", dependencies: ["BrightnessKit"]),
        .executableTarget(name: "monitor-dock-brightness-cli", dependencies: ["BrightnessKit"]),
        .testTarget(name: "BrightnessCoreTests", dependencies: ["BrightnessCore"]),
        .testTarget(
            name: "BrightnessKitTests",
            dependencies: ["BrightnessKit", "BrightnessTesting"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
