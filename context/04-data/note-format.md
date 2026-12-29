# Note format

## Folder
```
~/Library/Application Support/StickyNote/     (STICKY_NOTE_HOME overrides it, for tests and development)
├── notes/<uuid>.md        body
├── notes/<uuid>.json      state
├── revisions/<uuid>/<time>.md  earlier versions (ADR 0007), <time> in UTC: 2026-12-25T120000.000Z
├── attachments/<uuid>.png images; also .pdf and .m4a (ADR 0009)
├── sync.json              what was last the same in the sync folder (ADR 0012); only with sync
├── control                socket of the command `sticky`, only while Settings allows it (ADR 0010)
├── offer-copy             a day such as 2026-12-26; only until the user has answered whether to bring back a daily copy (ADR 0013)
└── lock                   held by the running app

~/Library/Application Support/StickyNote Copies/     (ADR 0013; beside the folder above, whatever its name)
├── 2026-12-26/<uuid>.md, .json   all notes as they were when that day began, for the last 14 days with a change
│                                 not-copied.txt there names files that could not be read that day
└── attachments/                  what they name
```
The same tree is in `Sticky Note Copies/<name of the Mac> <6 characters of its own>/` in the second folder, if the user chose one.

## Body
UTF-8 Markdown, one editor line per line. UTF-16 with a byte order mark is read too; the file becomes UTF-8 when the text
changes, after a copy of the original went to `revisions/`. A file in any other encoding is left alone, is not shown as a
note, and is named in an alert at launch.
Editor text on the left, file on the right.

| Editor | File |
|---|---|
| `⇥• item` (one tab per level) | `  - item` (two spaces per level) |
| `☐ item` | `- [ ] item` |
| `☑ item` | `- [x] item` |
| bold, italic | `**bold**`, `*italic*` |
| strikethrough, highlight, underline | `~~s~~`, `==h==`, `<u>u</u>` |
| link | `[text](url)`, or `[text](<url>)` when the address has spaces or unbalanced parentheses |
| PDF or recording | `[title](../attachments/<uuid>.pdf)` or `.m4a`: a link like any other |
| link to a note | `[title](<uuid>.md)`: the file name of that note (ADR 0011) |
| table | its rows as they are: `\| a \| b \|`, with `\| --- \| --- \|` as the second one |
| image | `![](../attachments/<uuid>.png)`. A description is read as text after the image; an image from elsewhere stays text |

Rules of our dialect:
- A marker switches its style on or off. Styles do not have to nest, and they end with the line.
- The writer never puts a marker next to the inside of a space: a style is trimmed to its first and last visible
  character, so other editors read it the same way.
- `\` escapes `\ * [ ]`, and the first character of `==`, `~~`, `<u>`, `</u>`, `![`, and of a list marker that is
  meant as plain text; also `=` or `~` next to a marker of the same character, and `!` before a link. When reading, `\`
  before any ASCII punctuation is an escape.
- A marker opens only before a visible character and closes only after one. Otherwise, or without a partner on its line,
  it is plain text, and so are longer runs of `*`, `=` or `~`. `2 * 3 = 6` therefore reads as written.
- `* item`, `+ item`, a tab per level and `[X]` are read as lists, and written back in the form above.

Reading what was written gives the same text and styles, except that styles are trimmed, list markers carry no style, and
line breaks become `\n`. The tests check this on generated input.

An image or file in `attachments/` that no note, as image or `picture`, and no earlier version uses is moved to the Trash at launch. Nothing is moved when a
note or its state could not be read, or when there was no note at all, because then the notes folder is probably missing.

## State
```json
{ "version": 4, "id": "…", "created": "…", "modified": "…", "paper": "yellow", "layer": "desktop",
  "frame": {"x":0,"y":0,"width":260,"height":240}, "isOpen": true, "isCollapsed": false,
  "isTranslucent": false, "fontSize": 14, "deleted": null,
  "reminder": {"due": "…", "repeat": "weekly", "early": "3d"}, "snoozed": "…",
  "isLocked": true, "picture": "<uuid>.png", "app": "com.apple.Safari", "pattern": "ruled" }
```
- Dates are ISO 8601. `frame` is the home frame when expanded, in AppKit screen coordinates.
- Every field may be missing and then has its default. The file name decides the id; without state, the dates come from the
  file.
- A `.md` file whose name is not an id is a note someone dropped in. It is renamed to `<new id>.md` at the next launch, with
  its text untouched. An unknown paper or layer reads as the default.
- `reminder.repeat` is absent or one of `daily`, `daily:2` (every other day, up to 366; version 4), `weekdays`, `weekly`, `weekly:2` (every two weeks), `monthly:5`,
  `weekly-on:1/3` (Mondays and Wednesdays; 1 is Monday, version 3), `yearly:20/12`, `lunar-monthly:15`, `lunar-yearly:10/3`. An unknown value reads as no repetition.
- `reminder.early` is absent or says how long before `due` the note rings as well: `30m`, 1 to 2880 minutes, or `3d`, 1 to 366 days at the
  same time on the clock (version 4, ADR 0016). `snoozed` at `due` then means that this early notice was answered.
- `reminder` and `snoozed` are absent when there is none. `snoozed` is when to remind again after "Snooze"; `due` stays as
  it was, because a repetition takes its clock time from it. Without a `reminder`, `snoozed` means nothing.
- `isLocked` and `picture` are absent when the note is not locked or has no picture (version 2, ADR 0008). `picture` is a
  file name in `attachments/`; one that leads elsewhere reads as none.
- `app` is the bundle id of the app the note shows with, `pattern` is `ruled` or `squares`. Both are absent when there is none (version 3,
  ADR 0011).
- The state in a sync folder has no `frame`, `layer`, `isOpen` and `isCollapsed`. Its `version` is a number of its own, still 3: nothing reads it. It adds `text` (the whole SHA-256 of its `.md`),
  `history` (the first 16 hex digits of that of each text before, newest last, at most 1000) and `stamps` (when each field was changed;
  `reminder` counts for `snoozed` too). `absent` lists images and files that were nowhere to be found. `"removed": true` marks a note
  that was removed for good (ADR 0012).
- What a later version wrote is kept (ADR 0015): fields that this version does not know, also inside `reminder`, a higher `version`, and
  the name of a paper, layer, pattern or repetition, and the size of the text, that it does not have. Such a value stays until
  somebody chooses another one. A note without text that has an unknown field is not empty, and is
  not removed as one. Not kept is something new inside `frame`, a `reminder` without a readable `due`, and a `picture` that leads elsewhere. A value
  of the wrong kind, such as a number for the paper, is damage, and the next save repairs it.
- A change of this format raises `version` and gets an ADR. The number is for
  people and later versions: reading does not depend on it. Reminders came in version 1.1 without raising it,
  files and tables in 1.3 (ADR 0009): the state did not change, and the text has no new syntax.
