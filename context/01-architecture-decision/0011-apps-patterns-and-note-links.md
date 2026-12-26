# 0011. State version 3: an app, a pattern, several weekdays; and links between notes are file links

- Status: Accepted
- Date: 2026-12-26

## Context
Four features need something in the files: a note that shows only with one app, patterned paper, a reminder on several weekdays,
and links between notes. Files of versions 1.0 to 1.3 must open, and 1.3 should lose as little as possible when it opens ours.

## Decision
The state gets `version` 3 with two new optional fields and one new form of an old one. The text gets no new syntax.

- `app`: the bundle id of the app the note shows with, such as `com.apple.Safari`. Absent: always shown.
- `pattern`: `ruled` or `squares`. Absent: plain. An unknown value reads as plain.
- `reminder.repeat`: `weekly-on:1/3` is every Monday and Wednesday; 1 is Monday, 7 is Sunday, ascending, at least two, no doubles. One
  weekday stays `weekly`. `due` is the first of the days.
- **A link to a note** is an ordinary named link whose address is the file name of that note: `[Shopping](<uuid>.md)`. Both files are in
  `notes/`, so the link works in any Markdown editor. The id does not change, so a new title breaks nothing. The words of the link are
  text of the note that has it, and stay as they are.

### A note with an app
- It is on the screen while that app is in front. Our own windows do not count as another app: the one before them stays in charge.
- It also shows, whatever is in front, while it has the keyboard, during Peek, when its reminder is due, and after somebody opened it
  (Library, menu, link, command) until the keyboard leaves it or another app comes to the front. So a command never seems to do nothing.
- Its header shows the icon of the app at rest, and the menu bar lists it like every open note, with that icon. A note that is
  hidden for this reason can always be found and freed there.
- The app is chosen from those that run, with the one in front first. An app that is not installed any more keeps its note hidden
  only from the desktop; the menu names it by its bundle id.

### Patterns
Lines are drawn under the text at the bottom of each line of it, with the ink of the paper, faint. They follow the text size and go on
to the end of the note. They are not drawn on a picture, on the printer's paper, or on cards. Drawing them changes neither the
text nor its layout, so F-20 is not touched.

## Alternatives considered
| Option | For | Against |
|---|---|---|
| Link by file name (chosen) | Any editor follows it; 1.3 keeps it | 1.3 beeps when it is clicked |
| `[[Title]]` | Known from other apps | Breaks with a new title, or needs every note rewritten |
| `sticky://note/<id>` | Can be used in other apps | Needs a URL scheme that web pages can call; no editor follows it |
| Several reminders per note | More general | A list to show, answer and edit for one rare wish |
| Pattern as a paper colour | No field | Eight papers times three |

## Consequences
- 1.3 drops `app` and `pattern` when it saves the state, and reads several weekdays as no repetition. Nothing a person wrote is lost.
- A link to a note that is in Recently Deleted opens nothing and says so; one to a note that is gone beeps.
- Export gives each note a new file name, so it has to rewrite the links. A link to a note that is not exported becomes its words.
