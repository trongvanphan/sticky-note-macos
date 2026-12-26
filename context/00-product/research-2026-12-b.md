# Research of 2026-12-26: what other apps have that 1.1 does not

> What came of it: everything marked **1.2** is built. The rest is in `../02-requirements/features.md` § Not built.

Continues `research-2026-12.md`. Read from public product pages only; they say what is sold, not how well it works. A lead,
not a decision: decisions are in `../02-requirements/features.md` and the ADRs.

## What was read
[Stickier](https://apps.apple.com/us/app/stickier/id6447073047?mt=12), [Noticky](https://apps.apple.com/us/app/noticky/id6770181778),
[Better Stickies](https://apps.apple.com/app/id6829862780), [Handy Note](https://apps.apple.com/app/id1403329571),
[AntNotes](https://apps.apple.com/us/app/antnotes/id808734429?mt=12), [Notel](https://getnotel.app/),
[SideNotes](https://apps.apple.com/sg/app/id1441958036), [Zhorn Stickies](https://www.zhornsoftware.co.uk/stickies/) (Windows),
[Google Keep backgrounds](https://9to5google.com/2022/03/18/upgrade-the-look-of-your-google-keep-notes-with-colors-and-backgrounds-heres-how/).
The page of "Sticky Notes - Notepad & Memo" was gone (404); a search extract says it has 50 pictures and accepts the user's own.

## Gaps

| Feature | Who has it | Verdict |
|---|---|---|
| Own picture as background | Stickier, Better Stickies; ready-made ones in Google Keep | **1.2**, F-28 |
| Paper patterns or styles | Noticky (Blueprint, Receipt, …), Notezilla ("Ruled Paper") | Later. Lines have to follow the text, in the drawing code that Vietnamese typing depends on (F-20) |
| Lock a note against editing and moving | Better Stickies, Noticky, Notel | **1.2**, F-29. Not a password: the files are readable |
| Sort the list of notes | Better Stickies | **1.2**, F-30 |
| Narrow the list by group | tags in Noticky and Handy Note | **1.2**, F-30 by paper colour, which every note has already |
| Show a note only with a chosen app | Noticky, AntNotes, Zhorn | Next candidate. Three apps have it, but a note that hides itself looks lost |
| Notes on every space, clickable links, trash, revisions | most | There since 1.0 or 1.1 |
| Opacity as a number | Handy Note, Noticky, AntNotes | No. Translucent is one tested value that stays readable |
| Word count | Handy Note | No. One app, and nobody asks for it |
| Pages or tabs in a note, templates, drawing, OCR, widgets | one app each | No. A second note does the same, or it is another app |
| Sync, AI, MCP, Touch ID, hiding from screen sharing | several | No, for the reasons in `research-2026-12.md` |

What nobody promises: that text stays readable on the picture. No page read says how a picture is made to fit or how it is
toned down. That is where ours can be better.
