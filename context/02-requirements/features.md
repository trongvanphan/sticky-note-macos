# Features of version 1

Ids are stable. "Check" is how it is proven: **T** an automated test, **A** seen in the running app.

## Notes on the desktop
| Id | Feature | Acceptance | Check |
|---|---|---|---|
| F-01 | New note | From the global shortcut, the menu bar, Command-N. The note opens under or near the pointer's screen centre, never exactly over another note, with the cursor in it. The front app stays front. | T A |
| F-02 | Layers | Desktop, normal, floating, per note. A focused note is lifted and goes back when focus leaves (ADR 0003). | T A |
| F-03 | Move, snap, resize | Drag by the header. Edges snap to other notes and the screen within 8 pt; holding Command turns that off. Smallest size 160 x 90. | T A |
| F-04 | Displays | A note whose display is gone moves onto one that exists. When the display returns, so does the note. | T |
| F-05 | Collapse | Double-click the header, or Command-Shift-M. Only the header stays, with the title. | T A |
| F-06 | Paper | Eight papers, each with a light and a dark version that follow the system. Ink contrast is at least 7:1. | T A |
| F-07 | Translucent | Per note. The paper becomes see-through, the text does not. | A |
| F-08 | Close, delete | Closing keeps the note in the Library. Closing an empty note removes it. Delete moves it to Recently Deleted; after 30 days it is removed. | T |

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
| F-13 | Menu bar | New note, Peek, Hide or Show all, Tidy Up, Stack, Library, Settings, Quit. Open notes listed by title. | A |
| F-14 | Global shortcuts | Control-Option-N new note, Control-Option-S Peek, Control-Option-L Library. Each can be changed or cleared. No accessibility permission needed. | T A |
| F-15 | Library | All notes as cards, newest edit first. Search ignores case and accents. Recently Deleted with restore. | T A |
| F-16 | Arrange | Tidy Up places open notes in columns without overlap on the screen each is on. Stack makes one pile per screen. | T |
| F-17 | Settings | Open at login, Dock icon, paper and layer for new notes, text design, shortcuts. | A |
| F-18 | Import, export | Import text, Markdown, RTF and RTFD files (Apple Stickies keeps RTFD). Export every note as Markdown. | T |
| F-19 | Languages | English and Vietnamese, following the system. | T |
