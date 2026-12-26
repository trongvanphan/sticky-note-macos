# 0013. Keep a copy of all notes for each day, beside the notes folder

- Status: Accepted
- Date: 2026-12-26

## Context
The complaint people make most about the notes app of macOS is that their notes were gone one morning (research of 26 December 2026, pull request 3).
Recently Deleted (30 days) and earlier versions (ADR 0007) help with one note, and both lie in the notes folder. Nothing helped when
that folder was lost or damaged, or when a deletion came from another Mac or a program and was noticed too late.

## Decision
With the first change of a day the app copies every note, and keeps the last 14 such days. It is always on.

- **Place.** `StickyNote Copies` beside `StickyNote`, always. A copy of the app with a folder of its own (`STICKY_NOTE_HOME`) has its
  copies beside that one. The user can choose a second folder, on another disk or in a cloud folder. It gets the same copies as well
  and never instead: a disk can be away, and then the first place would hold only old days. Each place works on its own, so a disk that
  does not answer stops nothing but itself. Each Mac has its own folder there, by name and a short id from its hardware and the account. The days of
  other Macs are offered too, with their name: that is how a new Mac finds the notes of a lost one.
- **Layout.** A folder per day with the `.md` and `.json` files as they are on the disk, and one `attachments` folder for all days. A
  file there never changes (ADR 0002), so it is copied once, and the links in the texts lead to it. `note-format.md` has the tree.
- **When.** With the first change of the store on a day that has no copy yet, and at once when a second folder is chosen. No timer
  (N-06). The files are read on the queue that saves, normally before that change is written. Writing happens on another queue: a slow
  disk never delays saving, and nothing on the main thread asks a chosen folder anything.
- **Whole or not at all.** Images first, each under a temporary name. Then the day, under a temporary name until it is complete. Old
  days go last, with the images that no kept day names.
- **A file that cannot be read** does not keep the others from being copied. Settings says so, and until it can be read or is gone no old
  day is removed: one of them may have its last good copy. The day lists what it lacks in
  `not-copied.txt`, so that a note is never brought back as if it had not had it.
- **A copy only adds.** "Bring Back Notes…" makes notes again that are gone, from Recently Deleted too. A note that is still here is
  not touched, whatever its text in the copy. What was in Recently Deleted then stays away. The notes come back closed, with the id they
  had, so that links work and sync tells the other Macs. A one-time reminder of the past is dropped.
  A note whose state, text or images cannot be read there stays away, and the user is told: brought back in part, it could never be
  made whole.
- **At launch**, when the notes folder is not there but copies are, the app offers the newest one instead of the welcome note,
  and again at the next launch until it has an answer, whatever that is.
- A failure is told in Settings and tried again with a change an hour later. It never keeps a note from being saved.

## Alternatives considered
| Option | For | Against |
|---|---|---|
| Copy on every change | Nothing is ever older than a minute | Many files, and earlier versions do that for each note |
| One zip file for a day | One file to carry away | Nobody can look into it, and every image is in it again |
| Hard links or clones | No space | Not on every disk, and damage to one file is damage to all |
| Only a chosen folder | Off the disk of the notes | Whoever needs it has not chosen one |
| Bringing back the whole state of a day | Simple to explain | It would undo what was written since |

## Consequences
- The copies lie on the same disk as the notes unless a second folder is chosen. Against a broken disk only that or Time Machine helps.
- "Delete Now" no longer removes a text from the disk at once: up to 14 copies may have it. The question says so.
- The space: the texts 14 times, and each image once more.
- 14 days on which something changed, not 14 days of the calendar: whoever is on holiday loses nothing.
