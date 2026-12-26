# Diagrams

Ten pictures of how the app works. The files here have Vietnamese labels for `docs/huong-dan.html`, those in `en/`
English ones for `docs/guide.html`. Both are drawn from one description. When a picture and a
specification or the code disagree, the picture is wrong.

| File | Shows | Sources |
|---|---|---|
| `01-overview.svg` | Ways to call the app, notes, library, the folder on disk | F-01, F-13 to F-15, F-21, F-25, N-10, N-20 |
| `02-layers.svg` | The three layers, and what lifts a note for a moment | ADR 0003 |
| `03-note-lifecycle.svg` | Open, closed, recently deleted, gone | F-08, ADR 0007 |
| `04-reminder-flow.svg` | From a written line to an answered reminder | ADR 0006, `context/04-data/reminder-phrases.md` |
| `05-architecture.svg` | Targets, main types, what they call in macOS | ADR 0001, 0002, 0004, `Package.swift` |
| `06-saving.svg` | From a key press to the disk; quitting; a disk that refuses | ADR 0002, 0007, N-10 to N-12 |
| `07-files-on-disk.svg` | What one note looks like as files | `context/04-data/note-format.md`, ADR 0008, 0009 |
| `08-reminder-clock.svg` | Who speaks when a reminder is due: the app or macOS | ADR 0006 |
| `09-build-and-install.svg` | Scripts, checks, CI | ADR 0005, `context/05-guidelines/verification.md` |
| `10-factory.svg` | An issue on its way to `main` | `docs/factory/README.md` |

Checked against version 1.3.0 on 2026-12-26. They are generated: change them with the `update-guide` skill, which also puts
them into the guide.
