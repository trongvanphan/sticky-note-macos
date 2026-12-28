# Progress

All 56 features are built; what is not is listed in `context/02-requirements/features.md` § Not built.
What the milestones mean: `GOAL.md` § Build order. Update this file in the change that makes a line untrue.

| Milestone | Status | Notes |
|---|---|---|
| M0 Goal, specifications, decisions, agent setup | Done | |
| M1 `StickyCore` | Done | |
| M2 Note windows | Done | |
| M3 Around the notes | Done | |
| M4 Bundle, icon, CI, measurements | Done | Every budget is met on the real bundle, and the app is installed. Numbers: `README.md` § Fast and light |
| M5 Version 1.1 (F-20 to F-27) | Done | Reminders, lunar dates, earlier versions, printing, Services |
| M6 Version 1.2 (F-28 to F-30) | Done | Picture on the paper, lock, order in the Library. The UI test uses all three with real mouse and keyboard |
| M7 Version 1.3 (F-31 to F-34) | Built, not all seen | Tables, PDFs, recordings, sharing. The UI test types a table and attaches a PDF through the file window |
| M8 Version 1.4 (F-35 to F-45) | Built, not all seen | Command and MCP server, notes with an app, links, lines on the paper, sync folder, several weekdays, calculations, several notes in one PDF, plain paste. The UI test uses the command, the lines, a link, an app and a calculation |
| M9 Version 1.5 (F-46) | Built | The shortcuts in a note can be changed. The UI test records some in Settings and uses them in a note |
| M10 Version 1.6 (F-47 to F-50) | Built, not all seen | Daily copies, text size for new notes, notes that step back, undo of a deletion. The UI test deletes a note, takes it back with the strip, and finds the copy of the day |
| M11 Version 1.7 (F-51 to F-53) | Built | A note keeps what a later version wrote (ADR 0015); reminders every few days, early notice, Upcoming. The UI test answers an early notice and opens Upcoming |
| M12 Version 1.8 (F-54 to F-56) | Built | `Tổng =` adds the lines above; the Library finds words in pictures, and they can be copied; a problem can be reported from the menu |

## Known gaps

- Daily copies (F-47): nobody has lost a real notes folder and taken the offer at launch, or used a second folder on a disk that is slow or
  was pulled out. The tests do both with made-up folders.
- "Bring Back Notes…" leaves out a note whose file here cannot be read, without a word. Its text is safe in the copy.
- Nobody has watched a translucent note step back (F-49): Reduce transparency was on in macOS on the Mac where the UI test ran.
- **Not notarized** (ADR 0005). A downloaded copy is stopped by Gatekeeper until the user allows it. Needs a paid Apple
  developer account, and should be solved before the app is offered to many people. `scripts/release.sh` and `docs/release.md` are ready for it;
  nobody could run the script to its end without the account.
- Nobody has seen a system notification of a reminder, its click, the permission question or the System Settings link in
  the installed app; of an early notice there are two. The note that comes forward while the app runs was seen.
- Nobody has typed with OpenKey or EVKey for real. The UI test sends what they send. Telex of macOS was not enabled on the
  test Mac; VNI was tested with real keys.
- The Intel half of the universal copy is built, but has not been run on an Intel Mac.
- Not tried by hand: VoiceOver, unplugging a second display, log out and log in, "New Sticky Note" in the Services menu of
  another app.
- Nobody has recorded with a real microphone, answered its permission question or opened the share menu. The tests use a
  pretend microphone.
- The sync folder was tried with two copies of the app on one Mac, not with two Macs and iCloud Drive or Dropbox between them.
- `sticky` was tried from a terminal and by Claude Code, not from the Shortcuts app or Claude Desktop.
- Nobody has saved a PDF of several notes through the save window, or pressed Command-V with "Paste text without its look" on.
- Nobody has imported real notes of Apple Stickies. Until 26 December 2026 the panel refused them; since then the same panel was
  tried with a made-up folder. macOS may ask whether the app may read data of another app.
- In the reminder window, a date without any word (1/5) is day/month also where the region writes the month first, and 12/30
  is not read. "On 1/5" and "Jan 5" are read right.
- More than about ten open notes with a picture go over the memory budget (N-02).
- On a sharp (2x) display 20 open notes go over it too: 93 MB, where a 1x display gives 70 MB. Measured with a simulated 2x display;
  106 to 113 MB were seen with two real ones connected.
- The bundle is 4,975,771 bytes with a budget of 5 MB (N-04), and a universal one for a release is larger still. The next feature has to make room, or the budget needs another look.
- The first search for words in pictures after an update takes over a minute (F-55), because macOS prepares its model for every new program.
- On the Mac of the last UI test, macOS gave test copies of 1.6.0, 1.7.0 and 1.8.0 no status item, so the menu in the menu bar was not checked there.
  > TODO: needs confirmation that the app that tidies the menu bar there is the reason.
- Shortcuts in a note (F-46) on a keyboard layout without Latin letters, such as Russian: the list may show "None" for a standard key and
  miss a clash. Telex and VNI use a Latin layout. > TODO: needs confirmation
- Phrases that are still read wrong: "thứ sáu đầu tháng sau" (the 1st, not the first Friday),
  "every other Monday and Wednesday", "every Monday or Wednesday", "thứ 2 hàng tuần và thứ 4 hàng tuần" and "mỗi thứ 2 8h và
  thứ 4 9h" (Mondays only), "cả thứ 2 lẫn thứ 4 hàng tuần" (once, on Monday), "T2-T6 8h, CN 9h" (Monday to Friday, but from
  Sunday), "mỗi thứ 2 và 4 đi bơi" (Mondays, as if the 4 counted something), "Mondays at 9" (once, the next 9:00), "the first Monday of every month" (once, next Monday), "a week from Monday"
  (this coming Monday), "Christmas at 10am" (the next 10:00), "tomorrow at 14.30" (9:00), "half 7 tonight" (19:00). The date is
  always shown before a reminder is set.
- Nobody has typed Chinese, Japanese or Korean with an input method, or used the app on a Mac set to another language than
  English or Vietnamese.
