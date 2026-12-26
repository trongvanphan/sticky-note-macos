# Features of version 1

All features F-01 to F-34 are built. What is not: § Not built, at the end. What nobody has tried by hand yet:
`PROGRESS.md` § Known gaps.

Ids are stable. "Check" is how it is proven: **T** an automated test, **A** seen in the running app.

## Notes on the desktop
| Id | Feature | Acceptance | Check |
|---|---|---|---|
| F-01 | New note | From the global shortcut, the menu bar, Command-N. The note opens under or near the pointer's screen centre, never exactly over another note, with the cursor in it. The front app stays front. | T A |
| F-02 | Layers | Desktop, normal, floating, per note. A focused note can be seen, and goes back when focus leaves (ADR 0003). | T A |
| F-03 | Move, snap, resize | Drag by the header. Edges snap to other notes and the screen within 8 pt; holding Command turns that off. Smallest size 160 x 90. | T A |
| F-04 | Displays | A note whose display is gone moves onto one that exists. When the display returns, so does the note. | T |
| F-05 | Collapse | Double-click the header, or Command-Shift-M. Only the header stays, with the title. | T A |
| F-06 | Paper | Eight papers, each with a light and a dark version that follow the system. Ink contrast is at least 7:1; on a picture (F-28) 4.5:1. | T A |
| F-07 | Translucent | Per note. The paper becomes see-through, the text does not. | A |
| F-08 | Close, delete | Closing keeps the note in the Library. Closing an empty note removes it, unless it has earlier versions (F-23), its file has text from another program, or a copy of its text failed: then it goes to Recently Deleted. One with a reminder or a picture, or a locked one, is only closed. Delete moves it to Recently Deleted; after 30 days it is removed. If another program changed its file after the deletion, it stays another 30 days. A text that another program wrote while the app runs goes to the Trash when its note is removed. | T |

## Writing
| Id | Feature | Acceptance | Check |
|---|---|---|---|
| F-09 | Rich text | Bold, italic, underline, strikethrough, highlight. Pasted text keeps these and takes the note's font and ink. Pasting a web address over a selection makes a link. | T A |
| F-10 | Lists | `- ` starts bullets, `[] ` a checklist. Return continues, Return on an empty item ends the list, Tab and Shift-Tab change the level, clicking a checkbox toggles it. Making lines into a list keeps every character of them. Nothing happens while an input method composes. | T A |
| F-11 | Images | Paste or drop an image. It is stored as a file and never drawn wider than the note. | T A |
| F-12 | Text size | Command-Plus and Command-Minus, per note. System, rounded, serif and monospaced designs, one setting for all notes. | T A |

## Around the notes
| Id | Feature | Acceptance | Check |
|---|---|---|---|
| F-13 | Menu bar | New note, Peek, Hide or Show all, Tidy Up, Stack, Bring Notes to This Screen, Library, Settings, Quit; Import, Export and About under More. Open notes listed by title. | A |
| F-14 | Global shortcuts | Control-Option-N new note, Control-Option-S Peek, Control-Option-L Library. Each can be changed or cleared. No accessibility permission needed. | T A |
| F-15 | Library | All notes as cards, newest edit first. Search ignores case and accents. Recently Deleted with restore. | T A |
| F-16 | Arrange | Tidy Up places open notes in columns without overlap on the screen each is on. Stack makes one pile per screen. | T |
| F-17 | Settings | Open at login, Dock icon, paper and layer for new notes, text design, shortcuts, and a button that shows the notes folder in Finder. | A |
| F-18 | Import, export | Import text, Markdown, RTF and RTFD files (Apple Stickies keeps RTFD), or a folder of them. The panel opens where Stickies keeps its notes, and Import with nothing selected takes that folder. Export every note as Markdown. | T |
| F-19 | Languages | English and Vietnamese, following the system; any other system language gives English. The guide exists in both, with the same sections and pictures. | T |

# Features of version 1.1

Chosen from `../00-product/research-2026-12.md` for the people the app was first offered to: everyone in Vietnam with a Mac.

| Id | Feature | Acceptance | Check |
|---|---|---|---|
| F-20 | Vietnamese typing | Telex and VNI of macOS, OpenKey and EVKey (which send Backspace and type again) give the right text in a plain line, a list item and a checklist item, at 20 ms per key. Nothing is reformatted in the middle of a word. Accents such as `Ẫ Ộ ỷ` are never clipped. Autocorrect, smart quotes and smart dashes are off. A checklist can be started without the `[` key: `- ` then Command-Shift-L, or the menu. | T A |
| F-21 | Reminders | ADR 0006. "Remind Me" (Command-Shift-R) reads the current line, shows the time it understood and offers quick choices. A line that starts with or contains "nhắc" or "remind me" and a time offers itself with a chip. The header shows the bell and the time. When due: Done, Snooze 10 minutes, 1 hour, tomorrow 9:00. | T A |
| F-22 | Lunar dates | `rằm`, `mùng 1`, `mùng 5 Tết`, `10/3 âm lịch`, and yearly days such as a giỗ, with leap months and 29-day months. A lunar day 30 falls on day 29 in a short month; a leap month counts for a yearly date only when the month itself is missing. | T |
| F-23 | Earlier versions | ADR 0007 | T A |
| F-24 | Paste plain | Command-Shift-Option-V pastes characters only | T |
| F-25 | From other apps | Select text anywhere, Services, "New Sticky Note". The note is seen, the keyboard stays with the other app | T A |
| F-26 | Print, PDF | Command-P prints the note on white with dark ink, "Export as PDF…" saves the same pages. No line or image is cut by the end of a page | T A |
| F-27 | Gather | "Bring Notes to This Screen" moves every open note onto the screen with the pointer, tidied | T |

# Features of version 1.2

Chosen from `../00-product/research-2026-12-b.md`.

| Id | Feature | Acceptance | Check |
|---|---|---|---|
| F-28 | Picture on the paper | ADR 0008. "Choose Picture…" in the paper menu takes photos and other pixel images macOS can read, not SVG. It fills the note, also after resizing, and shows on the card in the Library. Text is readable on every picture, light and dark. "Remove Picture" brings the plain paper back. A file that is no image, or ends in the middle, changes nothing and says so. It arrives without ending a word that is being composed. | T A |
| F-29 | Lock | Command-Option-L. Text, checkboxes, place and size stay as they are, and the note cannot be deleted from itself. A lock in the header shows it at rest; clicking it unlocks. Copying, searching, scrolling, collapsing, closing, look and reminders work. Tidy Up goes around locked notes, Stack leaves them out, "Bring Notes to This Screen" takes them along. An empty one is kept when it closes. Its card in the Library has a lock. | T A |
| F-30 | Order in the Library | One toolbar menu: by date edited, date created or title, and only the notes on one paper. The order is remembered; the paper is not, and the icon is filled while notes are left out. | T A |

# Features of version 1.3

What Apple Notes has and a sticky note can have too (ADR 0009).

| Id | Feature | Acceptance | Check |
|---|---|---|---|
| F-31 | Tables | "Insert Table", or rows typed as `\| a \| b \|` with `\| --- \| --- \|` below the first. Columns stand under each other while the table fits. Tab and Shift-Tab go from cell to cell, Tab after the last one and Return make a row, Return in an empty last row ends the table. A table copied from a web page stays one. | T A |
| F-32 | PDF in a note | Drop, paste or "Attach PDF…". It is copied, and a click opens it. Cut and paste between notes, export and import keep it. A file that no note and no earlier version uses goes to the Trash at launch. | T A |
| F-33 | Recording | "Record Audio" asks for the microphone the first time only. A strip shows that it records, with Stop; the recording is then in the note, and a click plays or stops it. Closing, locking or deleting the note, sleep and quitting end the recording and keep it. | T A |
| F-34 | Share | "Share…" gives text, images and files to the share menu of macOS, "Share as PDF…" the printed page. | T A |

# Not built

The only list of it. The reasons in full are in the research documents of `../00-product/` and the ADRs named here.

## Possible later, only if daily use asks for it

| Idea | What stands in the way |
|---|---|
| A note that shows only with a chosen app | Three other apps have it, but a note that hides itself looks lost |
| Links between notes | Have to survive a new title |
| Patterned paper | Lines have to follow the text, in the drawing that F-20 depends on |
| Sync through a folder of the user's choice | Needs file watching and an answer to conflicts first (ADR 0002); reviews of other apps often blame it for lost notes |
| One reminder on several weekdays ("Mondays and Wednesdays") | `Recurrence` has no form for it, so the note format would grow |
| Shortcuts actions | Need Xcode to build |
| Calculations in a note | No request known |
| Several notes in one PDF; plain paste as the default of Command-V | Named in the first research, never asked for |

## Decided against

| Idea | Why |
|---|---|
| A password for notes | These files cannot carry it safely (ADR 0009). F-29 is only a guard against accidents |
| Writing together, accounts, a server | No network code (N-20) |
| Currency, link previews, an updater inside the app | Need the network |
| AI | Heavy, and hard to square with "private" |
| Hiding notes from screen sharing | macOS does not keep that promise any more |
| Opacity as a number, word count, tabs in a note, templates, drawing, text recognition, widgets | One app each has it, or a second note does the same |
| Rating requests | Nobody asked to be asked |
