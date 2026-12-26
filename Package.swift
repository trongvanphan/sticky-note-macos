// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "StickyNote",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "StickyCore"),
        .target(name: "StickyApp", dependencies: ["StickyCore"]),
        .executableTarget(name: "StickyNote", dependencies: ["StickyApp"]),
        // `sticky` in the bundle: the command line and the MCP server (ADR 0010). Its name must differ from the app's in more than case.
        .executableTarget(name: "StickyCommand", dependencies: ["StickyCore"]),
        // Development only: draws sample windows to PNG files. Never shipped in the app bundle.
        .executableTarget(name: "StickyRender", dependencies: ["StickyApp", "StickyCore"]),
        .testTarget(name: "StickyCoreTests", dependencies: ["StickyCore"]),
        .testTarget(name: "StickyAppTests", dependencies: ["StickyApp", "StickyCore"]),
    ]
)
