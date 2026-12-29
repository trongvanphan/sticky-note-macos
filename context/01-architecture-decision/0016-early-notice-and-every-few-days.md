# 0016. A reminder can come early as well, and every few days

- Status: Accepted
- Date: 2026-12-28

## Context
Some things need time before they happen: an ancestor's death day, a passport that runs out, a train. "Giỗ ông 10/3 âm lịch, nhắc trước 3
ngày" set a reminder for the day itself, when it is too late to buy anything. And "cách ngày", every other day, as medicine is taken, could
not be said at all (`docs/build-log.md`, 2026-12-26). Both add to the format, which is safe since ADR 0015.

## Decision
- `reminder.repeat` may be `daily:2` to `daily:366`, counted from `due` as `weekly:2` is.
- `reminder.early` says how long before `due` the note also comes forward: minutes (`1m` to `2880m`) are a duration, days (`1d` to `366d`) keep
  the time on the clock. A week is 7 days and a month 30, and the app shows them so. One early notice for a reminder. `version` is 4.
- The note rings twice: at the early notice, and at the time itself. The banner of the first says "Coming up" and which time
  that is, not how far away: it may stand there for days, and nothing runs to keep such a number true (N-06). The notification gives the full date for the same reason.
- `snoozed` keeps its meaning, "remind again at". Before `due` it puts off the early notice, never beyond `due`. **At** `due` it says
  that the early notice was answered. "Done" writes that, and so does setting a reminder whose early notice is over already.
- **The app writes nothing on its own for this.** When nobody answers the early notice, the ring at `due` follows from the file and the
  clock (`Note.ringsAt`). An app step still only moves `due` forward and drops `snoozed`. Such a step keeps its old time stamp in the sync
  folder and wins or loses by its text; one that wrote `snoozed` would lose against the value before it, and two Macs would never be quiet.
- A repeating reminder that nobody answered moves on when the early notice of its next time comes, not only at that time: who went to
  Monday's meeting and never pressed Done is still told on Sunday. A notice that lies before the ring now on the screen is left out.
- Everywhere else the note says when the thing is, not when we ask (`Note.remindsAt`): bell, Library, `sticky`.
- The system gets both notifications, so a closed app misses neither.
- "Trước" is an early notice only right after the word that asks: "nhắc trước 3 ngày", "báo tôi trước 30 phút", "remind me an hour before".
  "Trước 3 giờ chiều" is a clock time, and "nhắc mọi người đến trước 15 phút" is about the others.

## Alternatives considered
| Option | For | Against |
|---|---|---|
| Early notice beside `due` (chosen) | One reminder, and a yearly one keeps both | A rule more for when it rings |
| Only move `due` to the earlier day | No new field | The note says the wrong day, and nothing comes on the day itself |
| Several reminders for a note | General | Needs a list and a window for it (ADR 0006) |
| A field `noticed` for "answered" | Plain | Older versions drop it and ring again |

## Consequences
- A Mac on 1.6 in the same sync folder reads `daily:2` as no repetition and does not know `early`. When it moves a repeating reminder on
  without an answer, the early notice is lost on every Mac. All Macs should have 1.7 before either is used.
- In the form a new reminder replaces the whole one before, its early notice too.
