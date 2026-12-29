# Non-functional requirements

Budgets are for a release build on Apple silicon with 20 open notes, five of them with a
picture. `scripts/measure.sh` measures the first five.

| Id | Requirement | Budget |
|---|---|---|
| N-01 | Launch: process start until all notes are ordered on screen | 500 ms |
| N-02 | Memory: physical footprint after 5 s idle | 80 MB |
| N-03 | CPU when idle, over 10 s | under 0.5 % |
| N-04 | App bundle size | 5 MB |
| N-05 | New note: from the command until the window is ordered in | 50 ms |
| N-06 | No timer, polling or animation while nothing happens. Windows app: the display thread of GPUI is the one exception (ADR 0014) | by design |

## Reliability
- N-10 Text is on disk within one second of the last keystroke, and at once on quit, sleep and log out.
- N-11 A write that fails keeps the text in memory, tries again on the next change, and tells the user once. Quitting or
  logging out with text that is only in memory asks first: Try Again, Save a Copy…, Quit Anyway, Cancel.
  Only text is kept like this. An image or file that cannot be stored is not added, and the message says so.
- N-12 One unreadable file never stops the others from loading, and is never deleted or overwritten by loading.
  The user is told at launch which files these are.
- N-13 A second copy of the app on the same folder quits instead of writing.

## Privacy
- N-20 No network code, no analytics. Links open in the default browser only when clicked.
- N-21 The command and the MCP server reach the app over a socket in the notes folder that only this user can open. It exists only while
  the user allows it (F-37). What an assistant reads goes wherever that assistant runs, and Settings says so.
- N-22 Sync writes to a folder the user chose. The app does not know which service carries it on (ADR 0012).

## Accessibility
- N-30 Every control has a label. Every action is in a menu, so all of them work from the keyboard.
- N-31 Reduce Motion turns off animation. Reduce Transparency turns off translucency.
