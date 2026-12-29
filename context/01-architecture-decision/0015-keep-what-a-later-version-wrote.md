# 0015. A note keeps what a later version wrote into it

- Status: Accepted
- Date: 2026-12-28

## Context
Two versions of the app can meet the same note: on two Macs with a sync folder, after somebody went back to an older version, and later
on Windows (ADR 0014). The sync folder already keeps fields that a version does not know (ADR 0012). The state file in the notes folder did
not: every save wrote only what this version had read. Collapsing a note was enough to lose the repetition of its reminder. That is also
why "every other night" could not be added (`docs/build-log.md`, 2026-12-26).

## Decision
A state file is written back with everything in it that this version could not read:
- fields that it does not know, also inside `reminder`, and a `version` higher than its own;
- a paper, layer, pattern or repetition whose name it does not have, and a size of the text outside its range. The note is shown with the
  default or the nearest size. The value stays until somebody chooses another one, also when that is what they see already.

A note without text that has a field we do not know is not empty: that field may be all there is in it. Closing it keeps it, deleting it
moves it to Recently Deleted, and a daily copy brings it back. For that, a Mac also copies such fields from the sync folder into its own
file. It never writes its copy back there.

Three things are not kept, so a later version must not count on them: something new inside `frame`, a `reminder` without a `due` that can
be read, and a `picture` that is not the name of a file in `attachments/`. It can use a field of its own for each.

Sync gets the name and not the default, so a Mac that cannot read "coral" never tells the others that the note is yellow.
An image that such a field names counts as used and does not go to the Trash.

A Mac that syncs reads again, after its update, what the version before could not read: the memory of sync has kept the value as it was in
the folder.

A value of the wrong kind, or a number too large for JSON, is no news from a later version but damage. It is repaired by the next save, as
before.

## Alternatives considered
| Option | For | Against |
|---|---|---|
| Keep it (chosen) | Nothing is lost, and the format can grow | One more field in `Note` that nobody sees |
| Do not save a note with a higher `version` | Simple | The note cannot be moved or edited |
| Drop it, as before | Nothing to do | Loses what a person set, without a word |

## Consequences
- `version` stays 3: nothing new is written.
- Versions up to 1.6 still drop these values from their own notes folder. Without a sync folder they are gone.
- After going back to 1.6 with a sync folder, that version takes the default it shows for a choice, and tells the other Macs "yellow". This
  follows from its code; nobody has tried it.
- After going back to an older version before sync has run, an older value of a new field in the folder replaces the newer one here.
- A later version writes a new field without content as `null`, or not at all. `false` or `[]` would count as content.
- An answer to a reminder whose repetition cannot be read removes the reminder, because nobody here knows its next time.
- A later version must give a new meaning a new name. Changing what a known name means would not be noticed.
