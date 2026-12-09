// swift-tools-version: 6.0
import PackageDescription

// MacStorageKit holds everything that is not a view — models, the engine
// service, the dashboard state — so it can be unit-tested without a window.
let package = Package(
    name: "MacStorage",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "MacStorageKit"),
        .executableTarget(name: "MacStorage", dependencies: ["MacStorageKit"]),
        .testTarget(name: "MacStorageKitTests", dependencies: ["MacStorageKit"]),
    ]
)
