# Macs without Xcode

2026-12-25. With only the Command Line Tools installed, `swift build` fails with `Unknown error parsing property list`,
and `swift test` does not find Swift Testing. Both are the machine. `scripts/swift.sh` and `scripts/test.sh` avoid them.
The warning that `--build-system native` is deprecated is expected (ADR 0005).

The first build in a new worktree took 40 s for release and about 55 s with tests, while the targets were still
almost empty. Expect more.
