# GOAL: Sticky Note for macOS

## Goal

A native macOS app that sticks notes on the desktop. It should feel like part of the system: instant to open,
nothing to notice while idle, and good-looking enough to leave on screen all day.

The first user is the owner, every day, on one Mac with displays that come and go. The app is then offered, free and open,
to everyone in Vietnam and in the rest of the world. It is one app for both. Vietnamese is a first language here, not a
translation: typing with any Vietnamese input method, times written the way people say them, lunar dates. English is the
language for everybody else, so nothing may need Vietnamese to be used or understood: app, guide, pictures.

## What we take from each reference

Ideas only. No code, artwork or text is copied from any of them. Tables, PDFs, recordings and sharing came from Apple Notes. Details: `context/00-product/reference-apps.md`.

| Reference | What we take | What we do differently |
|---|---|---|
| **Stickies** (Apple) | A note is a window, no "document" to manage; collapse to its title bar; float on top; translucent | Closing a note never deletes it; every note is searchable in one place |
| **Stickier** | Menu bar access, global shortcut, checkboxes, snapping | Return continues a checklist, Tab indents it, and turning lines into a list never loses text (its reviews ask for these) |
| **Notel** | Notes glued to the desktop, Peek with one keystroke, tidy piles, a palette per note, drag files in | A small set of features done well, not eighty |

## Principles, in order

1. **Never lose a word.** Saving is automatic and atomic; deleting is reversible for 30 days.
2. **Fast and light.** The budgets in `context/02-requirements/non-functional.md` are requirements, and
   `scripts/measure.sh` checks them.
3. **Beautiful by restraint.** Paper, ink and a soft shadow. Controls appear when the pointer does.
4. **Your files.** Each note is a Markdown file that any editor can open.
5. **Private.** No network code at all. Another program gets in only through a door the user opened (ADR 0010).

## Build order

| Milestone | Deliverable | Done when |
|---|---|---|
| M0 | Goal, specifications, decisions, agent setup | A new session can start from these documents alone |
| M1 | `StickyCore`: model, Markdown, store, geometry, list editing | Its tests pass, round trip included |
| M2 | Note windows: write, format, colour, layers, collapse, snap | F-01 to F-10 hold in the running app |
| M3 | Menu bar, shortcuts, library, settings, import and export | F-11 to F-18 hold |
| M4 | App bundle, icon, CI, measurements | Installed on the owner's Mac; every budget is met |
| M5 | Version 1.1: Vietnamese typing, reminders, lunar dates, earlier versions, print, services | F-20 to F-27 hold |
| M6 | Version 1.2: picture on the paper, lock, order in the Library | F-28 to F-30 hold |
| M7 | Version 1.3: tables, PDFs, recordings, sharing | F-31 to F-34 hold |
| M8 | Version 1.4: command and MCP server, notes with an app, links, patterns, sync folder, calculations | F-35 to F-45 hold |
| M9 | Version 1.5: shortcuts in a note can be changed | F-46 holds |
| M10 | Version 1.6: daily copies, text size for new notes, notes that step back, undo of a deletion | F-47 to F-50 hold |
| M11 | Version 1.7: what a later version wrote is kept; reminders every few days, early notice, Upcoming in the Library | F-51 to F-53 hold |
| M12 | Version 1.8: totals, words in pictures, reporting a problem | F-54 to F-56 hold |

Beside these, a Windows app is planned, in Rust (ADR 0014, issue #15). It has no milestone until its prototype was tried on a Windows PC.

What may come later and what was decided against: `context/02-requirements/features.md` § Not built.

## Non-goals

An account, a server, telemetry, plugins, AI inside the app, collaboration, a password for notes (ADR 0009), an iOS app, a general notes app with folders.
