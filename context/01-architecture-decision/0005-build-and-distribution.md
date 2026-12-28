# 0005. Build with SwiftPM and a script, without an Xcode project

- Status: Accepted
- Date: 2026-12-25

## Context
The app must build on a Mac that has only the Command Line Tools. There is no paid Apple developer account.

## Decision
- SwiftPM builds the binary. `scripts/build-app.sh` makes `dist/Sticky Note.app` (Info.plist, icon, translations)
  and signs it ad hoc. `scripts/install.sh` copies it to `/Applications`.
- Tests use Swift Testing. `scripts/test.sh` adds the framework paths that the Command Line Tools need.
- No App Sandbox: an ad hoc signed app gains little from it, and the notes folder should be easy to reach.

## Alternatives considered
| Option | For | Against |
|---|---|---|
| SwiftPM and a script (chosen) | Text files only, works everywhere, same scripts in CI | We own the packaging scripts |
| Xcode project | Usual | Needs Xcode; a project file agents edit badly |

## Consequences
- An app downloaded from the internet is stopped by Gatekeeper, because it is not notarized. Building it locally is
  the supported way to install.
- With an account, `scripts/release.sh` signs with a Developer ID and has the app notarized (`../../docs/release.md`).
- Because the signature is ad hoc, macOS may ask for permissions again after an update.
- Tools without Xcode use `--build-system native` (`scripts/swift.sh` decides). SwiftPM calls that option deprecated:
  drop it when the default build system works with the Command Line Tools.
