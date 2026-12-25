# 0007. Keep earlier versions of a note's text as files

- Status: Accepted
- Date: 2026-12-25

## Context
Saving at once protects against a crash, not against a person who selects all and types. Reviews of every reference app
contain lost notes.

## Decision
- Before a body is overwritten, its previous text is copied to `revisions/<id>/<UTC time>.md` when the newest copy is more
  than ten minutes old, or when the change removes more than half of a text of at least 40 characters, or all of a shorter one.
- The removal is also measured against the longest text that has no copy yet, and that text is what is kept: deleting in
  steps counts like deleting at once. It is remembered in memory, only while the file has less text, and not across a
  restart. Lines that are still there do not count as removed, wherever they are. A text that a copy of the last ten
  minutes has in full is not copied again.
- A file that another program changed while the app runs is always copied before it is overwritten, and so is one that is not
  UTF-8. To notice this, the app remembers a hash of what it last read or wrote.
- A copy that fails does not stop the new text from being saved. The user is told that the version is missing, not that the
  note is.
- Kept: the newest 20 of a note, and none older than 90 days except the newest one. They go when the note is removed for good.
  Checked when a copy is made, so the versions of a note nobody edits stay.
- The note's menu offers "Earlier Versions". Restoring first saves the current text as a revision, so it can be undone.
- A note that is empty now but has revisions is not empty when it is closed or deleted: it goes to Recently Deleted.
  So does one whose file has text from another program, and one whose text could not be copied while the app runs.
- When a note is removed for good and its file is not what the app last read or wrote, the file goes to the Trash. If that
  fails, it stays and the user is told. The body is removed before the versions, so a note that cannot go keeps them.
- Images named in a kept revision count as used.

## Alternatives considered
| Option | For | Against |
|---|---|---|
| Copies of the body (chosen) | Plain files, trivial to understand and to recover by hand | Some repeated text; notes are small |
| Git or diffs | Compact | Machinery nobody asked for |
| Rely on Time Machine | Nothing to do | Many people have none |
