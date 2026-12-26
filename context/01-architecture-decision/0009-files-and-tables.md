# 0009. Files are links, tables are lines of text, and there is no password

- Status: Accepted
- Date: 2026-12-26

## Context
Apple Notes has tables, PDFs, recordings, sharing and a password. The owner asked for whatever of that can be done. Earlier
research called these bloat; the request overrides that where a small, sound version exists. Notes stay Markdown files that
earlier versions can open without losing anything.

## Decision
- **A PDF or a recording** is copied to `attachments/<uuid>.pdf` or `.m4a`, and the text has an ordinary named link to it.
  The format keeps `version` 2: there is no new syntax and no new field. Only these two kinds, and only names we gave.
- **A table** is rows of text with pipes, as in Markdown. Columns are aligned by space that is only a look (`.kern`), never by
  characters. A table wider than the note is not aligned.
- **Sharing** hands a copy to the share menu of macOS. The files of a note go along as files.
- **No password.**

## Alternatives considered
| Option | For | Against |
|---|---|---|
| Link (chosen) | 1.1 and 1.2 show it, write it back unchanged and never remove the file | Looks plainer than a first page |
| Image syntax with a preview | Prettier | Earlier versions draw an empty box; a page is unreadable at 260 pt |
| `NSTextTable` | Real cells | Each cell is a paragraph, which breaks "one editor line per line", on which lists and files rest |
| A grid of its own for tables | Real cells | A second editor, with its own undo, input methods and accessibility |
| Encrypted notes | What Apple has | See below |

Encryption was refused because these files cannot carry it safely. An encrypted body looks empty or damaged to the
clean-up, to closing and to earlier versions, which would remove or overwrite it. Texts from before stay in earlier versions,
backups and snapshots, so "encrypted" would promise too much. A key bound to Touch ID needs a paid developer identity. A
forgotten password loses the text, against the first principle. The lock (F-29) stays what it is: a guard against accidents.

## Consequences
- The clean-up at launch has to look at the addresses of links, not only at the text.
- Cutting and pasting between notes needs a pasteboard type of our own, or the link to a file would be lost.
- A cell cannot contain a pipe; pasted ones become `¦`.
- macOS asks for the microphone. The app is signed ad hoc, so it may ask again after an update. A notarized build will need
  the entitlement `com.apple.security.device.audio-input`.
