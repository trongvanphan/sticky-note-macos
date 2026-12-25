// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "StickyNote",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "StickyCore"),
        .target(name: "StickyApp", dependencies: ["StickyCore"]),
        .executableTarget(name: "StickyNote", dependencies: ["StickyApp"]),
        // Development only: draws sample windows to PNG files. Never shipped in the app bundle.
        .executableTarget(name: "StickyRender", dependencies: ["StickyApp", "StickyCore"]),
        .testTarget(name: "StickyCoreTests", dependencies: ["StickyCore"]),
        .testTarget(name: "StickyAppTests", dependencies: ["StickyApp", "StickyCore"]),
    ]
)
