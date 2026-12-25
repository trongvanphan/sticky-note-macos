# 0007. Keep earlier versions of a note's text as files

- Status: Accepted
- Date: 2026-12-25

## Context
Saving at once protects against a crash, not against a person who selects all and types. Reviews of every reference app
contain lost notes.

## Decision
- Before a body is overwritten, its previous text is copied to `revisions/<id>/<UTC time>.md` when the newest copy is more
  than ten minutes old, or when the change removes more than half of a text of at least 40 characters, or all of a shorter one.
- Kept: the newest 20 of a note, and none older than 90 days except the newest one. They go when the note is removed for good.
  Checked when a copy is made, so the versions of a note nobody edits stay.
- The note's menu offers "Earlier Versions". Restoring first saves the current text as a revision, so it can be undone.
- A note that is empty now but has revisions is not empty when it is closed or deleted: it goes to Recently Deleted.
- Images named in a kept revision count as used.

## Alternatives considered
| Option | For | Against |
|---|---|---|
| Copies of the body (chosen) | Plain files, trivial to understand and to recover by hand | Some repeated text; notes are small |
| Git or diffs | Compact | Machinery nobody asked for |
| Rely on Time Machine | Nothing to do | Many people have none |
