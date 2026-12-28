# Sticky Note for macOS

Sticky notes that live on your Mac's desktop. Native, small, quiet, and free.

**[User guide](https://trongvanphan.github.io/sticky-note-macos/en/)** · **[Hướng dẫn tiếng Việt](https://trongvanphan.github.io/sticky-note-macos/)** ([bản ngắn](docs/huong-dan.md))

![Notes on a desktop: checklists, a recipe, an outline](docs/images/hero-en.png)

- **On the desktop, not in the way.** A note rests on the desktop, among your windows, or above all of them. You choose
  for each note. `⌃⌥S` brings every note to the front for a look and sends them back.
- **A new note from anywhere.** `⌃⌥N`, write, done. The app you were in stays in front.
- **Checklists, lists, bold, highlight, links, images.** Type `[] ` for a checklist and `- ` for bullets.
- **Tables, PDFs and recordings.** A table is typed or pasted, a PDF is dropped in, a recording is one command away. Send a
  note through the share menu of macOS, as text or PDF.
- **Your picture on the paper.** Any photo as the background, toned down just enough that the text stays readable.
- **Ruled and squared paper**, with the text on the lines at every size.
- **A note for one app.** It shows only while that app is in front.
- **Links between notes**, and sums: end a line with `=`, press Return, and the result is there. `Total =` adds the lines above.
- **Words in pictures** are found by the search too, and can be copied. Your Mac reads them itself.
- **Lock a note** you only want to read, so that nothing moves or changes it by accident.
- **Reminders in plain words.** Write "remind me at 9pm tomorrow" or "every 3 days at 8am", and add "remind me 30 minutes
  before". The note shows the date it understood before anything is set. **Upcoming** in the Library has them all, day by day.
- **English and Vietnamese**, following your Mac. Nothing rewrites what you type, and accents are never cut off. In
  Vietnamese, "nhắc tôi 9h tối mai", "mỗi thứ 2, 4, 6", "nhắc trước 3 ngày" and lunar dates (`rằm`, `mùng 5 Tết`) work too.
- **Hard to lose anything.** Saved as you type. Deleted notes stay for 30 days, each note keeps earlier versions, and a copy of all notes is kept
  for the last 14 days on which something changed.
- **Claude Code can write them for you**, if you allow it. See [Assistants](#assistants).
- **Two Macs, the same notes**, through a folder in iCloud Drive or Dropbox that you choose. Two edits of one note give two
  notes. Not yet tried with two real Macs.
- **Your notes are files.** Markdown in a folder on your Mac. No account, no network code, no tracking.

![Reminders: a note that offers one, one that is due, and collapsed notes](docs/images/reminders-en.png)

## Fast and light

Measured by `scripts/measure.sh` on the Mac it was built on, an Apple Silicon one, on 26 December 2026:

| | Measured | Limit we set |
|---|---|---|
| Start until the notes can be used | 361 ms | 500 ms |
| New note | 23 ms | 50 ms |
| Memory with 20 notes, 5 of them with a picture | 71 MB | 80 MB |
| Processor while nothing happens | 0 % | 0.5 % |
| App on disk, for one kind of processor (version 1.8) | 4.98 MB | 5 MB |

## Install

You need macOS 14 or later. Building takes the free Command Line Tools (`xcode-select --install`), not Xcode.

```bash
git clone https://github.com/trongvanphan/sticky-note-macos.git
cd sticky-note-macos
scripts/install.sh
```

An app you build yourself opens without questions. A copy that was **downloaded** is stopped by macOS the first time,
because this app is not notarized by Apple: that takes a paid developer account. Open it once, then go to System Settings,
Privacy & Security, and choose Open Anyway. Do that only for a copy from a source you trust.

`scripts/build-app.sh --universal` builds a copy for Intel Macs too. It is built but has not been run on one yet.

Something does not work, or you miss something? Menu bar, More, "Report a Problem…". Vietnamese is welcome, too.

## Keys

| | | | |
|---|---|---|---|
| `⌃⌥N` | New note, anywhere | `⌘⇧L` | Checklist |
| `⌃⌥S` | Peek at all notes, anywhere | `⌘⇧U` | Bullets |
| `⌃⌥L` | Library, anywhere | `⌘↩` | Tick the line |
| `⌘⇧R` | Remind me | `⌘1` to `⌘8` | Paper |
| `⌘W` | Close; the note stays in the Library | `⌘⌥1`, `2`, `3` | Desktop, normal, floating |
| `⌘⌥L` | Lock or unlock | | |
| `⌘⇧M` | Collapse | `⌘+`, `⌘-` | Text size |

The global shortcuts and the ones in a note can be changed in Settings. All keys: [`interaction.md`](context/03-design/interaction.md).

## Assistants

Claude Code, other assistants that speak MCP, and your own scripts can add notes, and more if you allow it. This is off until you
choose a permission in Settings, Assistants. Set Up… there copies the right command for you:

```bash
claude mcp add --scope user sticky-note -- '/Applications/Sticky Note.app/Contents/Helpers/sticky' mcp
```

The same from Terminal, after Set Up…, Copy Command for Terminal:

```bash
sticky add "remind me at 9pm tomorrow to call Mum"
sticky list
sticky --help
```

Nothing can be deleted for good this way, the text of a locked note cannot be changed, and a text of yours that is replaced stays among the
earlier versions. What an assistant reads is sent to the company that runs it; "Add notes only" gives it nothing to read.

## Your notes on disk

They are in `~/Library/Application Support/StickyNote`: for each note a Markdown file with the text and a JSON file with
its colour and place, and a folder with images, PDFs and recordings. Menu bar, More, Export copies them all out as Markdown.
The daily copies lie beside it in `StickyNote Copies`; menu bar, More, Bring Back Notes takes missing notes out of them. The format:
[`note-format.md`](context/04-data/note-format.md).

## Working on it

Swift 6 and AppKit, built with SwiftPM, no dependencies. `scripts/test.sh` runs the tests, `scripts/check.sh` everything
that can run without taking over the screen. Start with [`AGENTS.md`](AGENTS.md), [`GOAL.md`](GOAL.md) and
[`context/`](context). Changes come as pull requests: [`CONTRIBUTING.md`](CONTRIBUTING.md).

Ideas came from Apple Stickies, Stickier and Notel. No code, artwork or text was taken from them.

MIT licence.
