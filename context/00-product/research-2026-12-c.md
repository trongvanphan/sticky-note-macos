# Research of 2026-12-26, part three: what people complain about, and what they praise

Continues `research-2026-12.md` and `research-2026-12-b.md`, compared with version 1.4. A lead, not a decision: decisions are in
`../02-requirements/features.md` and the ADRs. Nothing below is built because it stands here.

> What came of it: proposals 2 to 5 are built in 1.6 (F-47 to F-50, ADR 0013), not all of them as proposed: the copies lie beside the notes,
> a second folder is a choice, and on the desktop a deletion is undone with a strip instead of Command-Z. Not built: 1, 6, 7, the line that
> says where to report a problem, and the test for the jump. The text below is as it was written, against 1.4.

## What was read

599 reviews from Apple's public review feed (stores US, GB, CA, AU, VN), fetched on 26 December 2026:

- **Sticky note apps, 144:** Antnotes 56, "Stickies - Sticky notes app" 28 (not Apple's), Quick Note 20, Sticky Notes + Widget 18,
  SideNotes 6, Stickier 6, JotNow 5, Quick Sticky Notes 4, Sticklets 1.
- **Large note apps, 405:** Apple Notes 200, Bear 106, Google Keep 99. Notability (50) was fetched and not used: it is about handwriting.
- Product pages of Antinote, Notel, Noticky, SideNotes, Tot and Raycast Notes.

**Limits.** The feed gives at most the newest reviews of a store, not a sample, and those of Apple Notes and Keep are mostly about the
phone. It failed for some stores, so a missing app says nothing. Counts come from a word search and are approximate, except the 21 below, which
were read one by one. Reddit, G2 and TrustRadius could not be read; no Vietnamese forum thread was found. Nobody was interviewed.

## 1. Complaints, and where we stand

| Complaint | Evidence | Version 1.4 | Gap |
|---|---|---|---|
| **Notes are gone** | 21 of the newest 50 Vietnamese reviews of Apple Notes ("tự nhiên mất hết ghi chú"); about 46 of 405 for the large apps, 5 of 144 for sticky notes | Saved within a second, 30 days in Recently Deleted, 20 earlier versions, sync that never deletes because a file is missing | All of it lives in **one folder**. Without sync or Time Machine there is no second copy |
| **The app does not open, or closes by itself** | About 19 large, 4 sticky ("app won't open" after download) | Not known to crash | **Not notarized**: macOS stops a downloaded copy. To a new user that is the same complaint |
| **Text size and fonts** | About 29, two of them Vietnamese: "cần chế độ thay đổi … kích cỡ chữ mặc định" | Size per note, one design for all | **No size for new notes**: always 14 pt |
| **Asked to pay, to rate** | About 37; "Stop asking me to rate this every week" | Free, never asks | None. Worth saying on the web page |
| **Search fails** | About 34, nearly all Apple Notes, Keep and Bear | Library ignores accents, Command-F inside a note | Words in pictures are not found |
| **No sync, or bad sync** | About 37 | Sync folder (F-41) | Never tried with two real Macs |
| **Looks dated, or colours got worse** | About 31. Antnotes: warped edges. Keep: a new palette, "washed out" | Eight tested papers | None. Lesson: never change a paper people already use |
| **The note jumps when size or colour changes** | About 8 | **Checked, does not happen**: see below | A test that keeps it so |
| **Pasted text brings its look** | 6 | F-24, F-45 | None |
| **Notes rearranged after a restart or a display change** | 7 | F-04 | A note on one space is not known to return to that space. > TODO: needs confirmation |
| **Lists: no checkboxes, lines deleted** | 9 | F-10 | None |
| **Wrong note deleted, no undo** | A few | Recently Deleted | Command-Z does not bring a deleted note back |
| **More highlight colours** | 5 | One colour | The note format has one `==`, so this needs an ADR |

**The jump, measured.** A note of 80 long lines, scrolled to the middle, with the cursor at the top; in a test window on 1.4, not in the installed app.
Text size +1 and +5, serif, another paper, wider, narrower and taller: the line at the top stayed the same in all seven.

## 2. What people praise in other apps

| Praised | Where | We have it? |
|---|---|---|
| Simple, fast, good-looking, not bloated | More than half of the good Bear reviews (38 of 69); Antnotes: "there aren't bells & whistles distracting me" | Yes, and every new feature can lose it |
| A note tied to one app | 5 reviews of Antnotes, all four or five stars | F-38. Two ask for one web page: needs access to other apps, no |
| Steps back when not used: see-through at rest | 7 reviews, all five stars; "what made it 5 stars" | Half. Translucent (F-07) is the same all the time |
| Paid once, or free | Bear is blamed for its subscription, SideNotes praised for one payment | Free |
| Stays where it was after the display returns | Antnotes: "literally a dream" | F-04 |
| Pictures in a note, copied out again | Stickies (not Apple's), Antnotes | F-11 |
| Calculations, sum of a list, timer | Sold by Antinote; reviews of it on Setapp are 99 % positive, without saying why | Calculations F-43. No sum |
| Text out of a picture | Sold by Antinote | No |
| Widgets | About 12, mostly Keep on the phone | No. A note on the desktop layer is what a widget would be |
| An answer from the developer | Antnotes, Quick Note, Quick Sticky Notes; a review of Bear went from one star to five | Neither the app nor the README says where to report a problem |

## 3. Proposal, in this order

| # | What | Why | Size |
|---|---|---|---|
| 1 | **Notarize** | Without it the first impression is "app won't open". Needs the owner: USD 99 a year | S, plus the account |
| 2 | **A daily copy of all notes** in a second folder, made with the first change of a day, the newest 14 kept, with "Restore from a Copy…". Settings says when the last one was made | Loss is the largest fear, most of all in Vietnam, and it is principle 1. No timer needed (N-06) | M, ADR |
| 3 | **Text size for new notes** in Settings | Asked for in both languages | S |
| 4 | **Step back at rest**, per note: paper goes see-through when the note is not used, and is solid under the pointer or with the keyboard | Best loved detail of the closest rival | S to M |
| 5 | **Command-Z after deleting a note**, while no text is being edited | Cheap, and answers the same fear as 2 | S |
| 6 | **Words in pictures**: found by the Library search, and "Copy Text from Picture" | Runs on the Mac without a network. The system recognizer lists Vietnamese on macOS 27; on 14, and its quality, > TODO: needs confirmation. Reverses a line of "Decided against", so the owner decides | M |
| 7 | **Sum of a list**: `tổng =` or `sum =` adds the amounts above | Small step from F-43, fits shopping and spending lists. No review asks for it | S to M |

Beside these: a line in the README and in About that says where to report a problem, a test for the jump, and the real tries that `PROGRESS.md` still lists, first of all two Macs with iCloud Drive.

**Not proposed:** timers (a reminder does it), web page notes, widgets, folders, collaboration, handwriting, fonts and sizes inside one note. Each has a
few voices, and the praise for simplicity is louder. Highlight colours wait until a user of this app asks.

## Sources

- Reviews: `https://itunes.apple.com/<store>/rss/customerreviews/page=<n>/id=<app>/sortBy=mostRecent/json`, with
  [Apple Notes](https://apps.apple.com/app/id1110145109), [Google Keep](https://apps.apple.com/app/id1029207872),
  [Bear](https://apps.apple.com/app/id1091189122), [Antnotes](https://apps.apple.com/app/id808734429),
  [Stickies - Sticky notes app](https://apps.apple.com/app/id1572061218), [Quick Note](https://apps.apple.com/app/id1472935217),
  [Sticky Notes + Widget](https://apps.apple.com/app/id1150887374), [SideNotes](https://apps.apple.com/app/id1441958036),
  [Stickier](https://apps.apple.com/app/id6447073047), JotNow and Sticklets (no link kept), [Quick Sticky Notes](https://apps.apple.com/app/id6740142714)
- [Antinote features](https://antinote.io/features) and [its Setapp reviews](https://setapp.com/apps/antinote/customer-reviews),
  [Notel](https://getnotel.app/), [Noticky](https://apps.apple.com/us/app/noticky/id6770181778), [Tot](https://tot.rocks/),
  [Raycast Notes](https://manual.raycast.com/notes)
