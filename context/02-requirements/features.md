# Features of version 1

Features F-01 to F-34 are built; F-35 to F-45 are version 1.4, F-46 is version 1.5, F-47 to F-50 are version 1.6, F-51 to F-53 are version 1.7, F-54 to F-56 are version 1.8, and `PROGRESS.md` says which of them are done. What is not: § Not built, at the end. What nobody has tried by hand yet:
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
| F-07 | Translucent | Per note. The paper becomes see-through, the text does not. Only while nobody uses the note (F-49). | A |
| F-08 | Close, delete | Closing keeps the note in the Library. Closing an empty note removes it, unless it has earlier versions (F-23), its file has text from another program, or a copy of its text failed: then it goes to Recently Deleted. One with a reminder, a picture or a field of a later version (ADR 0015), or a locked one, is only closed. Delete moves it to Recently Deleted; after 30 days it is removed. If another program changed its file after the deletion, it stays another 30 days. A text that another program wrote while the app runs goes to the Trash when its note is removed. | T |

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
| F-18 | Import, export | Import text, Markdown, RTF and RTFD files (Apple Stickies keeps RTFD), or a folder of them. The panel opens where Stickies keeps its notes, and Import with nothing selected takes that folder. Export every note as Markdown. No file in the chosen folder is replaced: an image or file whose name is taken there by another one gets a new name. | T |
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

# Features of version 1.4

A way in for assistants such as Claude Code, and what the list of open ideas still had.

| Id | Feature | Acceptance | Check |
|---|---|---|---|
| F-35 | Command `sticky` | ADR 0010. `add`, `append`, `replace`, `tick`, `untick`, `remind`, `list`, `search`, `show`, `open`, `delete`. A note added is on the screen within a second, and the keyboard stays where it is. "nhắc tôi 9h tối mai gọi khách" sets the reminder and says for when. Text also comes from standard input. `--json` gives data. Every error says what to do, with exit code 1. | T A |
| F-36 | MCP server | ADR 0010. `sticky mcp` offers the same as tools, to clients of the 2026-07-28 protocol and of those before it. Claude Code lists the tools and adds a note. | T A |
| F-37 | Permission | Settings: Off (default), Add notes only, Add, read and change notes. Off: no socket exists. "Add only" never gives text back. Buttons copy the setup for Claude Code, Claude Desktop and the terminal. Next to it stands where text goes that an assistant reads. | T A |
| F-38 | Note with an app | ADR 0011. "Show Only With" and an app: the note is there while that app is in front. Opening it by any command shows it all the same. Its header and the menu bar show the app's icon, and "Always Show" frees it. | T A |
| F-39 | Links between notes | ADR 0011. "Link to Note" lists the notes, or "Copy Link to Note" in one and paste in another. A click opens the note, also after its title changed. Export keeps the links working. | T A |
| F-40 | Patterned paper | ADR 0011. Plain, Ruled, Squares, per note. The text stands on the lines at every size, and is as readable as before. | T A |
| F-41 | Sync folder | ADR 0012. Two copies of the app with one chosen folder get each other's notes, edits, deletions, images and files. A file that goes missing removes nothing. Two edits of one note give two notes. | T A |
| F-42 | Several weekdays | "thứ 2 và thứ 4 hàng tuần", "mỗi thứ 2, 4, 6", "every Monday and Wednesday" repeat on those days, and the form offers them. | T |
| F-43 | Calculations | Return at the end of a line that ends in `=` writes the result: `35.000 x 3 =` gives `105.000`. + - x * / : ( ) and %, with the separators the line itself uses, or else those of the region. Exact decimals. Anything that is no calculation is an ordinary Return, and undo takes the result back. | T A |
| F-44 | Several notes in one PDF | "Export as PDF…" for the selected cards of the Library: one file, each note begins on a page of its own. | T |
| F-45 | Plain paste by default | A setting: Command-V pastes text without its look. Images, files and tables are pasted as before. | T |
| F-46 | Shortcuts in a note | "Note Shortcuts…" in Settings lists every command of a note. Each takes new keys, also one that had none, or is cleared; "Restore Defaults" brings all back. Keys in use are refused, and the message names their command. All menus show the new keys. | T A |
| F-47 | Daily copies | ADR 0013. The first change of a day copies all notes, and the last 14 copies are kept, also in a second folder if one is chosen. "Bring Back Notes…" adds the notes of a day that are gone and changes no other. Without a notes folder the app offers the newest copy at launch. | T A |
| F-48 | Text size for new notes | A setting. "Normal Size" goes back to it. Notes that are there keep their size. | T |
| F-49 | Notes step back | The paper of a translucent note is solid while the pointer is on it, it has the keyboard, or a reminder shows at its bottom. Else it is see-through. The change is soft, and at once with Reduce Motion. | T A |
| F-50 | Undo a deletion | A note deleted from the note itself leaves a strip with Undo in its place for six seconds, which never takes the keyboard. Command-Z in the Library, and "Undo Delete" in the menus, bring back one deletion after the other until the app quits. An open note comes back open, where it was. | T A |
| F-51 | Every few days | A reminder can come back every 2 to 366 days: "cách ngày 8h", "every 3 days at 8am". | T |
| F-52 | Early notice | ADR 0016. "Giỗ ông 10/3 âm, nhắc trước 3 ngày", "remind me 30 minutes before". The note comes forward early, saying what is coming up, and again at the time itself. Done or Snooze on the early notice leaves the time itself as it is. The form shows it before it is set. | T A |
| F-53 | Upcoming | In the Library, all notes with a reminder in the order of their time, under Due Now, Today, Tomorrow, Next 7 Days and Later. In Vietnamese the day and the later dates also have their lunar date. Search and the choice of paper work as elsewhere. | T A |
| F-54 | Totals | Return at the end of `Tổng =`, `Total =` or `Sum =` adds the amounts that end the lines above, up to an empty line or the total before, with their unit: `Rau 15.000đ`, `Thịt 120.000đ` give `135.000đ`. Also results of calculations and the last column of a table. A line that can be read in two ways leaves the total out. | T A |
| F-55 | Words in pictures | The search of the Library also finds words in the pictures of notes, and "Copy Text from Picture" in the menu of a picture copies them. macOS reads them on this Mac, in Vietnamese and English, and only when somebody searches or copies. | T A |
| F-56 | Report a problem | "Report a Problem…" in the menus opens a form on GitHub in the browser, with the versions of the app and of macOS filled in and nothing else. | T |

# Not built

The only list of it. The reasons in full are in the research documents of `../00-product/` and the ADRs named here.

## Possible later

| Idea | What stands in the way |
|---|---|
| Actions for Shortcuts and Siri of its own | App Intents need `appintentsmetadataprocessor`, which only Xcode has (checked on 28 December 2026). The build in CI could have them, but not a copy built with the Command Line Tools, which is the one the owner uses and we can test. "Run Shell Script" with `sticky` (F-35) does the same today |
| Notes in Spotlight | It works: a small ad hoc signed app put a note into CoreSpotlight in 7 ms and found it with and without accents (tried on 28 December 2026). To decide first: the text of all notes would lie in an index of macOS too, so it should be a setting that is off, and leave out locked notes. The bundle has 0.02 MB left (N-04) |
| A recording as text | Vietnamese is only in the older recognizer of macOS 26, after a download, and its quality is not measured |

## Decided against

| Idea | Why |
|---|---|
| A password for notes | These files cannot carry it safely (ADR 0009). F-29 is only a guard against accidents |
| Writing together, accounts, a server | No network code (N-20) |
| Currency, link previews, an updater inside the app | Need the network |
| AI inside the app | Heavy, and hard to square with "private". An assistant the user already has can be let in (F-35 to F-37) |
| Hiding notes from screen sharing | macOS does not keep that promise any more |
| Opacity as a number, word count, tabs in a note, templates, drawing, widgets | One app each has it, or a second note does the same |
| Rating requests | Nobody asked to be asked |
