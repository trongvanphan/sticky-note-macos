# 0003. Give each note one of three layers and lift it while it is edited

- Status: Accepted
- Date: 2026-12-25

## Context
"Stuck on the desktop" means below the windows. A note there cannot be seen while you type into it if a window covers
it, and a new note from the global shortcut would open out of sight.

## Decision
Each note rests on a layer. The note with keyboard focus is lifted, and returns when it loses focus. On the Normal layer it
is not lifted (correction of 2026-12-26, below).

| Layer | Window level at rest | Spaces |
|---|---|---|
| Desktop (default) | just above the desktop icons | all, stationary |
| Normal | normal | the one it is in |
| Floating | floating | all, over full-screen apps too |

- Focused note of the Desktop layer, any note during Peek, a note made through the Services menu until it was looked at, a
  note not on the Normal layer while its reminder form is open, or a note whose reminder is due until it is answered or clicked (ADR 0006): floating level. The last one is also on every space.
- Correction, 2026-12-26: lowering a window's level puts it in front of the windows on the new level. A Normal note that was
  lifted therefore ended up in front of the app the user had gone to. A focused Normal note now stays on the normal level,
  where it is in front anyway. For Peek we remember which windows were in front of each Normal note, and at the end order
  it behind the nearest one that still exists. The order comes from `CGWindowListCopyWindowInfo` and needs no permission.
- Notes are `NSPanel`s with `.nonactivatingPanel`: they take the keyboard without activating our app, so the app the
  user was in stays frontmost and gets focus back.
- The app runs as an accessory (no Dock icon) unless the user turns the Dock icon on.
- We move windows ourselves. Only a move by the user changes a note's home frame. When displays change, every note is
  placed again from its home frame, clamped to a screen that exists.

## Alternatives considered
| Option | For | Against |
|---|---|---|
| Only normal and floating | Simple | Not "on the desktop"; it is what Stickies does |
| Always below windows | Pure | Cannot write in a covered note |
| WidgetKit | Real desktop widgets | No text editing in a widget |

## Consequences
- Positions set by third-party window managers are not remembered after a restart.
