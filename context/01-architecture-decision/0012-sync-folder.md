# 0012. Sync copies notes to a folder the user chooses, and never deletes because a file is missing

- Status: Accepted
- Date: 2026-12-26

## Context
People with two Macs want the same notes on both. ADR 0002 left it open: "put the folder in iCloud Drive" needs file watching and an
answer to conflicts. Services such as iCloud Drive and Dropbox move files late, in any order, one of a pair without the other, may take
a file away from the disk to save space, and settle conflicts by themselves by picking one side. Reviews of other apps blame sync for
lost notes. Losing a word is the worst failure.

## Decision
The notes folder stays where it is and stays the truth for this Mac. A second folder, chosen in Settings, gets a copy of every note.
The app compares the two and carries changes across. Off by default. It is still no network code: the service moves the files.

### What is there
`<chosen>/Sticky Notes/` with `notes/<id>.md`, `notes/<id>.json` and `attachments/`. The state there has only what belongs to the note:
`created`, `modified`, `paper`, `pattern`, `app`, `fontSize`, `isTranslucent`, `isLocked`, `picture`, `deleted`, `reminder`, `snoozed`. Place,
layer, open and collapsed belong to each Mac. It also has:

- `text`: SHA-256 of the `.md` it belongs to. While the two do not fit, one of them has not arrived: the note waits, in both
  directions, unless they are left over from texts of ours. See "Files that do not fit".
- `history`: the first 16 hex digits of the SHA-256 of the texts that this one replaced, newest last, at most 1000. Each pause in
  typing is a text, and a Mac that slept for longer than the history reaches back finds a conflict where there is none.
- `stamps`: for each field, when a person last changed it.
- `removed`: true for a note that was removed for good. Its `.md` is gone. It is a field with a stamp like the others.
- `absent`: images and files of the note that the Mac which wrote this did not have, and did not find there either. See Caution.

`reminder` and `snoozed` are one field with one stamp, `stamps.reminder`: "Done" and "Snooze" answer the same ring, and half of each
would skip one. Files with a stamp for each are read, and the later one counts for both.

Fields that this version does not know are kept when it writes the file again.

### What this Mac remembers
`sync.json` in the notes folder: for each note the SHA-256 of the text as we wrote it here and as it was there (two numbers, because two
versions of the app may write the same text differently), its history, the shared fields with their stamps, and the ids of notes removed
for good here with the SHA-256 of their last text. Written after the files, never before.

### When
Two seconds after the launch, when the windows are there, two seconds after a change of a note, when a note loses the keyboard, and
when macOS reports a change in the folder (FSEvents). No polling (N-06). A pass that finds nothing new writes nothing, so two Macs never answer each other for ever.

### Texts
"Here" is what `NoteStore` holds in memory, not the file, which lags behind. It is judged and changed in one step on the main thread.

| Here | There | What happens |
|---|---|---|
| same | same | nothing |
| changed | same | written there; the replaced SHA joins the history |
| same | changed, and our last text is in its history | taken here, with its `modified`; the text that was here goes to the earlier versions by the rules of ADR 0007, and always if it is not certain that the other Mac had seen it |
| same or changed | an older text of ours, from our history | the service brought back an old file: ours is written again |
| otherwise | | two edits of one text, also when the service has picked one of them. See below |
| present | missing | written again. **A missing file never removes or changes a note here** |
| missing | present | a new note here, unless it was removed for good here |

**Two edits:** the note keeps the text of this Mac. The other one becomes a new note beside it, whose first line says that it is the other
version. In this order: the new note is saved here, then our text is written there with both histories and the other text's SHA in it, then
`sync.json`. If the new note cannot be saved it is taken out again, or each pass would make one more. An empty text gets no note.
The other Mac then finds its own text in the history and takes ours without a second conflict. If both Macs do this
at the same moment, there is one note too many. That is allowed; one too few is not.

### Files that do not fit
A `.md` and a `.json` that do not belong together, or one without the other, are written again from here if both hold:

- the `.md` there, if there is one, is a text that this Mac knows (its present, last or an earlier one);
- the `.json` there, if there is one, is for our text, or does not list our text as replaced. If it lists it, a newer text is on
  its way. (After changing a text and changing it back both sides list each other. Then a state with a shorter history than ours
  is an old one.) Without a `.md`, the `.json` has to be for a text that this Mac knows.

Otherwise the note waits. Waiting alone is not enough, because nothing may be on its way:

1. A writes text 1, then text 6. The service puts the old pair of text 1 back on B, sees a conflict with the new pair of A, and
   leaves the `.md` of text 1 beside the `.json` of text 6. B cannot know what that is. A wrote both and repairs it.
2. The app ends after it wrote the `.md` and before the `.json`. The next launch finds its own text beside the state of the one before.

### Fields
For each field the later stamp wins; for equal stamps the greater value as text, which both Macs compute alike. `created` is the
earliest, `modified` the latest. A value here that differs from `sync.json` was changed by a person and gets the time of now.
So a reminder set on one Mac and a paper chosen on the other in the same second both survive.

A text counts more than a deletion that did not know it. A deletion that arrives for a note whose text was changed here since the last
pass is not taken: the note stays, and says so there. When a new text arrives for a note that was deleted here, and whoever wrote it
had not got the deletion, the note comes back.

A repeating reminder that nobody answers goes on to its next time by itself. That is no change by a person: the new time keeps the
old stamp, so a reminder that was removed on one Mac does not return from another that was offline and went on ringing.

### Removed for good
Only when `NoteStore` reports the removal of a note, never because it is absent, does this Mac write `removed` there
and take the `.md` away. When it later finds the same text there without the mark, it writes the mark again. Another text there is
somebody's edit: the note comes back. So does the same text when `removed` was taken away later than it was set here: that is a restored
note. A Mac that finds the mark moves its note to Recently Deleted, unless its text was changed since; restoring it there takes the mark
away.

### Caution
- A copy of the app with `STICKY_NOTE_HOME` ignores the folder in the settings, which it shares with the installed app. It syncs only
  with `-syncFolder <path>` on its command line.
- Before it writes, the app looks whether the files there are still those it judged. If not, it judges again.
- A note that has the keyboard waits (F-20).
- A note waits for images and files that are not there yet. A Mac that has lost one, and does not find it there, writes the text all
  the same and lists the name in `absent`. Nobody waits for a name in that list. When the file turns up on one of the Macs it is copied
  as always.
- Links in the folder are not followed, and a `.md` or `.json` over 20 MB is not read: the folder comes from elsewhere.
- A note may be removed here while a file is written there. After every wait the app looks again, and the removal counts.
- A file that cannot be read here (`unreadable`) or there is left alone, on both sides.
- If the folder `Sticky Notes` is missing, for example because a disk is not connected, nothing happens and Settings says so. It is made
  only when the user chooses the folder.
- An empty note that never had a text is not copied.
- When a Mac joins a folder that already has notes, they arrive closed, in the Library. Later ones arrive open if they are new.
- Names that a service made ("… (conflicted copy).md") are ignored; the texts are in the notes of the Macs that wrote them.
- Reading and writing there happens on a queue of its own, with file coordination, because a file may first have to be fetched.
- The app may end at any time. A change that did not get there is found at the next launch, because it differs from `sync.json`. A
  removal leaves nothing to find, so `sync.json` gets it before the app quits.
- Turning sync off leaves both folders as they are and forgets `sync.json`.

## Alternatives considered
| Option | For | Against |
|---|---|---|
| Copy and compare (chosen) | A fault of the service cannot reach the notes here; works offline | Every note twice on disk |
| Move the notes folder into the synced one | No new code but watching | Two apps write one folder; a file that is late or taken away looks like a deleted note |
| Compare with the last common text only | Simpler | When the service picks one of two edits, the other Mac takes it for a new version of its own |
| CloudKit | Apple does conflicts per record | Paid developer account, a server, network code |
| Last writer wins | Simple | Loses words |

## Consequences
- Settings of the app and window places are not synced, on purpose. Earlier versions stay on the Mac that made them.
- A reminder rings on both Macs; answering it on one stops the other when the file arrives.
- Images that no note uses any more are never removed from the chosen folder: another Mac may need them in an earlier version.
- A person who edits a `.md` in the chosen folder makes it unfit for its state, and the note waits. Settings says how many wait.
- A clock that is wrong by hours decides fields wrongly, never texts.
- A third timer that does not repeat: the two seconds after a change.
