// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Control",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Control"),
        .testTarget(name: "ControlTests", dependencies: ["Control"]),
    ],
    // Window management stays on the main thread. The launcher passes snapshots to
    // background workers for indexing and matching.
    swiftLanguageModes: [.v5]
)
