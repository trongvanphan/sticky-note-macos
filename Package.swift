// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "StickyNote",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "StickyCore"),
        // Windows and menus wait for the user and not for the processor, so they are built for size (N-04). The rules stay built for speed.
        .target(name: "StickyApp", dependencies: ["StickyCore"], swiftSettings: [.unsafeFlags(["-Osize"], .when(configuration: .release))]),
        .executableTarget(name: "StickyNote", dependencies: ["StickyApp"]),
        // `sticky` in the bundle: the command line and the MCP server (ADR 0010). Its name must differ from the app's in more than case.
        .executableTarget(name: "StickyCommand", dependencies: ["StickyCore"]),
        // Development only: draws sample windows to PNG files. Never shipped in the app bundle.
        .executableTarget(name: "StickyRender", dependencies: ["StickyApp", "StickyCore"]),
        .testTarget(name: "StickyCoreTests", dependencies: ["StickyCore"]),
        .testTarget(name: "StickyAppTests", dependencies: ["StickyApp", "StickyCore"]),
    ]
)
