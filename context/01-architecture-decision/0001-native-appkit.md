# 0001. Build with Swift and AppKit, without dependencies

- Status: Accepted
- Date: 2026-12-25

## Context
The app is many small text windows that stay on screen all day. It needs exact control over window level, spaces,
focus without activation, dragging and text layout. It must be small and use no CPU when idle.

## Decision
Swift 6 (strict concurrency) and AppKit for every window. No SwiftUI, no web view, no third-party package.
Three targets, and `StickyRender`, a development tool that draws sample windows and is not shipped:

| Target | Holds | May import |
|---|---|---|
| `StickyCore` | Model, Markdown, list editing, store, geometry, palette, search | Foundation, CoreGraphics types |
| `StickyApp` | Windows, text view, menus, shortcuts, library, settings | StickyCore, AppKit, Carbon (hot keys only), ServiceManagement, UserNotifications (ADR 0006), AVFAudio (ADR 0009), ImageIO, UniformTypeIdentifiers |
| `StickyNote` | `main.swift`, nothing else | StickyApp |

`StickyCore` never imports AppKit. Anything that can be decided without a window belongs there and has a test.

## Alternatives considered
| Option | For | Against |
|---|---|---|
| AppKit (chosen) | Full control of `NSPanel` and `NSTextView`; smallest footprint; starts fastest | More code for settings and library |
| SwiftUI | Less code for forms | Window level, non-activating panels and rich text still need AppKit; the framework costs memory in an app that is always running |
| Electron / Tauri | Web skills | A web view per note, or one huge one; far outside the memory budget; not native text |

## Consequences
- Views are built in code. Keep each view small and give shared parts one home.
- macOS 14 is the oldest system supported.
