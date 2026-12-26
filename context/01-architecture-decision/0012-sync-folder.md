# 0012. Sync copies notes to a folder the user chooses, and never deletes because a file is missing

- Status: Accepted
- Date: 2026-12-26

## Context
People with two Macs want the same notes on both. ADR 0002 left it open: "put the folder in iCloud Drive" needs file watching and an
answer to conflicts. Services such as iCloud Drive and Dropbox move files late, in any order, may take a file away from the disk to
save space, and settle conflicts by themselves. Reviews of other apps blame sync for lost notes. Losing a word is the worst failure.

## Decision
The notes folder stays where it is and stays the truth for this Mac. A second folder, chosen in Settings, gets a copy of every note.
The app compares the two and carries changes across. Off by default. It is still no network code: the service moves the files.

**What is in it.** `<chosen>/Sticky Notes/`, with `notes/` and `attachments/` as in the note format. The state there has only what
belongs to the note: dates, paper, pattern, app, text size, translucent, locked, picture, deleted, reminder. Place, layer,
open and collapsed belong to each Mac.

**When.** At launch, a moment after a save, and when macOS reports a change in the folder (FSEvents). No timer (N-06).

**How.** For each note this Mac remembers the text and state that were last the same on both sides (`sync.json` in the notes
folder, fingerprints only). Then, separately for text and state:

| Here | There | What happens |
|---|---|---|
| same | same | nothing |
| changed | same | copied there |
| same | changed | taken here; the text that was here goes to the earlier versions first |
| changed | changed | equal now: nothing. State: the newer `modified` wins. Text: see below |
| any | missing | **never removes a note here.** Written again, unless it is in Recently Deleted here |
| missing | there | a new note here, open, unless it is deleted there |

**Both texts changed:** the note keeps the text of this Mac, and the other text becomes a new note beside it, whose first line says that
it is the other version. Nobody has to choose at that moment, and nothing is lost. The new note is synced like any other.

- **Removed for good** on one Mac (Delete Now, or 30 days): the text there goes, and the state stays as a mark `"removed": true`.
  The other Mac moves its note to Recently Deleted, if its text did not change since. If it did, the note comes back.
- A note arrives only when all its images and files are there. Until then it waits for the next change.
- A file there that cannot be read, or is no note, is left alone.
- While a word is being composed in a note, what arrives for it waits (F-20).
- A copy that a service made of a conflict ("… (conflicted copy).md") has no name we know and is ignored: both Macs had their
  own text in their own folder, so the text it holds is in the earlier versions of one of them.
- Turning sync off leaves both folders as they are. Turning it on with a folder that has notes joins them, by id.
- Reading and writing there happens on a queue of its own, with file coordination, because a file may first have to be fetched.

## Alternatives considered
| Option | For | Against |
|---|---|---|
| Copy and compare (chosen) | A fault of the service cannot reach the notes here; works offline | Every note twice on disk |
| Move the notes folder into the synced one | No new code but watching | Two apps write one folder; a file that is late or taken away looks like a deleted note |
| CloudKit | Apple does conflicts per record | Paid developer account, a server, network code |
| Last writer wins | Simple | Loses words |

## Consequences
- Settings of the app and window places are not synced, on purpose.
- A reminder is on both Macs and rings on both; answering it on one stops the other when the file arrives.
- Images that no note uses any more are never removed from the chosen folder: another Mac may need them in an earlier version.
- Two Macs that both edit a note offline end with two notes. That is meant.
