# 0006. Read reminder times ourselves, one reminder per note

- Status: Accepted
- Date: 2026-12-25

## Context
People write "nhắc tôi 9h tối mai". Apple's date detector reads that as tonight (`../00-product/research-2026-12.md`),
and knows no lunar dates, on which much of Vietnamese family life runs. A reminder at the wrong time is worse than none.

## Decision
- `StickyCore/ReminderParser` reads Vietnamese, with or without accents, and English. Its behaviour is the table
  `../04-data/reminder-phrases.md`; every row is a test. `StickyCore/LunarCalendar` computes Vietnamese lunar dates for
  UTC+7 by itself, because the system calendar for them needs macOS 26.
- A note has at most one reminder: `due` and an optional recurrence, in its state file.
- Nothing is set without a confirmation that shows the full date, and the lunar date when the phrase was lunar.
- When due, the note itself comes forward, lifted, with Done and Snooze in it. A system notification is added when the
  user has allowed them; it also covers the time the app is not running. Permission is asked when the first reminder is
  set, not before.
- One timer, for the next due time only. It is set again on wake and on a clock or time zone change. A reminder missed
  while the Mac slept or the app was closed shows once, marked late. A repeating one then moves to its next future time.

## Alternatives considered
| Option | For | Against |
|---|---|---|
| Own parser (chosen) | Right for Vietnamese, testable, no network | We maintain it |
| `NSDataDetector` | Free | Wrong for the most common Vietnamese phrases |
| Apple Reminders through EventKit | Syncs to the phone | Full access to the user's reminders for one feature; the note does not come forward |
| Several reminders per note | Flexible | Needs a list, and an interface for it; a second note does the same |

## Consequences
- The app is signed ad hoc, so macOS may forget the notification permission after an update. The note coming forward does
  not depend on it.
