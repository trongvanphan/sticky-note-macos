# 0014. Build the Windows app in Rust, with GPUI for the interface and Win32 for the system

- Status: Accepted
- Date: 2026-12-28

## Context
Many people in Vietnam use Windows, and the app should serve them as well as it serves people on a Mac. AppKit does not
exist there. The owner prefers Rust, wants the notes to look as good as on the Mac, and wants them to stay on the desktop.

Read in the code of GPUI 0.3.0 and its dependency tree for Windows, not tried on a Windows PC:
- A window gives its `HWND` through `HasWindowHandle`, so Win32 can work on it.
- The tree has HTTP types (`gpui_http_client`, `http`), but no crate that opens a connection.
- **It is never quite idle.** A thread wakes at every refresh of the display and asks each open window to be drawn again, also when
  nothing changed (`begin_vsync_thread` in `gpui_platform_windows`). What that costs with 20 notes is not known.
- It uses version 0.62 of the crate `windows`. The newest is 0.101.

## Decision
The Windows app is a second app in this repository, in Rust, in the Cargo workspace `windows/`. GPUI draws everything a person
sees in a window. Win32, through the crate `windows`, does what belongs to the system: layers, staying on the desktop, global
shortcuts, tray icon, open at login, notifications.

The Mac app stays as ADR 0001 says. Nothing in `Sources/` changes for Windows.

| Crate in `windows/crates/` | Holds | May use |
|---|---|---|
| `sticky-core` | Rules that need no window. Its tests also run on a Mac | `serde`, `serde_json`, `jiff`, `unicode-normalization`, `unicode-segmentation`, `uuid`, `sha2` |
| `sticky-platform` | Calls to Win32 | `sticky-core`, `windows`, `raw-window-handle` |
| `sticky-app` | Windows, editor, Library, settings | `sticky-core`, `sticky-platform`, `gpui`, `gpui_platform`, `raw-window-handle`, `unicode-segmentation` |

Tests may also use `proptest`, and those of `sticky-app` also `windows`, to send keys and read the window order. What these
crates bring along is allowed with them.

- **Another direct dependency needs a new ADR.** The list says what may be used, not what must be.
- `gpui` and `gpui_platform` are pinned to `=0.3.0` from crates.io, `Cargo.lock` is committed, and `windows` has the version that GPUI
  uses. A new version of GPUI is a change of its own, with typing, memory and idle CPU checked again.
- No network code (N-20), and none may come in with a crate. CI runs `cargo tree` for the Windows target and fails on `reqwest`,
  `hyper`, `ureq`, `curl`, `rustls`, `native-tls`, `openssl`, `tokio`, `socket2` or `async-net`. `gpui_http_client` and `http` are
  only types and may stay. `windows` can open connections without another crate, so the check also refuses its features
  `Win32_Networking*` and `Networking*` in our own `Cargo.toml` files. The change that adds `windows/Cargo.toml` adds this check.
- The Windows workflow uses no actions but those of `actions/`. The runner brings Rust.
- The contract between the two apps is `context/04-data/note-format.md` and the sample files in `Tests/Samples/`, which the tests of both
  read. The Windows workflow runs for changes in `windows/`, in `Tests/Samples/` and in its own file. The samples are
  marked `-text` in `.gitattributes`, so that Windows gets the same bytes. A rule that changes in one app changes in the
  other, or an issue says that it has to.
- Our own code runs nothing while nothing happens (N-06). The thread of GPUI is the one known exception, and the CPU budget below
  judges it.
- Budgets of the prototype: 20 idle notes in under 150 MB of private memory and under 0.5 % CPU. The budgets of the finished app
  are set after it was measured on a real PC.

**The prototype decides whether GPUI stays** (issue #16). A person tries it on a Windows PC: fast typing with UniKey and EVKey,
memory and idle CPU with 20 notes, a desktop note after Win+D. If typing, memory or idle CPU fails and cannot be repaired, a new ADR replaces GPUI with
plain Win32, Direct2D and RichEdit. `sticky-core` is not affected.

## Alternatives considered
| Option | For | Against |
|---|---|---|
| GPUI and Win32 (chosen) | One language; free drawing, translucent windows; full access to the system | The editor is ours to build; GPUI still changes; more memory than plain Win32 |
| Rust, Win32, Direct2D and RichEdit | Least memory; RichEdit is a finished editor that Vietnamese keyboards know | Every view is drawn by hand; translucent paper with RichEdit is hard |
| C# with WPF | Mature editor, quick to build | More memory, a runtime to install or to carry; not the language the owner wants |
| Tauri | Small installer, web skills | A web view for each note, or one huge one, as in ADR 0001 |
| Swift on Windows | `StickyCore` could be shared | No interface library to rely on |
| One app in GPUI for both systems | One source | Gives up a Mac app that is finished and meets its budgets |

## Consequences
- Every rule exists twice, in Swift and in Rust. The shared sample files are what keeps them equal.
- The Windows app cannot run on the Mac where it is written. CI builds and tests it, and a person has to try it.
- `frame` in the note format is in AppKit screen coordinates. How Windows stores a place on the screen is decided before its store is
  built, with an ADR if the format changes. It gets a field of its own, and `frame` keeps its meaning (ADR 0015).
- GPUI is under the Apache 2.0 licence: the installer has to carry its licence and those of the other crates.
