# Macs without Xcode

2026-12-25. The development Mac may have only the Command Line Tools (`xcode-select -p` ends in `CommandLineTools`).

- `swift build` stops within a second with `Unknown error parsing property list`. That is the default build system, not
  `Package.swift`. `scripts/swift.sh` selects `--build-system native`, and the deprecation warning it prints is expected.
- `swift test` does not find Swift Testing without extra framework paths, which `scripts/swift.sh` adds.
- `iconutil`, `codesign`, `plutil` and `swift <file>.swift` work. `actool`, `xcodebuild` and `xctrace` are missing, so an
  asset catalog or an Icon Composer file cannot be part of the build.
- CI has Xcode, and may have another Swift version. Code that compiles here can fail there.
