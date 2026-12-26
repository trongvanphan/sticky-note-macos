# 0002. Store each note as a Markdown file with a JSON state file

- Status: Accepted
- Date: 2026-12-25

## Context
Losing text is the worst failure. Notes number in the tens or hundreds and are short. The user should own the data.

## Decision
One folder, two files per note: `<id>.md` (body) and `<id>.json` (state). Images, PDFs and recordings go to `attachments/`.
The exact format is `context/04-data/note-format.md`.

- Every write is atomic (temporary file, then rename) and happens on one serial background queue.
- The body is written only when text changed, the state only when state changed. They hold independent facts, so a
  crash between the two writes loses nothing.
- All notes are in memory while the app runs. Search is a scan.
- A `.md` file without state is a valid note: it gets default state. Unreadable state never hides a body.

## Alternatives considered
| Option | For | Against |
|---|---|---|
| Markdown files (chosen) | Readable anywhere, one bad file harms one note, easy to back up | We write a small Markdown reader and writer |
| SQLite / Core Data | Queries, transactions | Nothing to query at this size; opaque; one file to corrupt |
| RTFD per note | Free from `NSTextView` | Stores colours and fonts, so papers and dark mode fight the text; unreadable |
| One JSON for all | Simplest | Each keystroke rewrites everything; one corruption loses all |

## Consequences
- Only what Markdown can say is stored: bold, italic, underline, strikethrough, highlight, links, images, lists,
  and since 1.3 tables and links to files (ADR 0009).
  Fonts and colours come from the note's paper and settings. Pasted text takes the note's look, on purpose.
- Sync could later be "put the folder in iCloud Drive"; it would need file watching and conflict handling first.
