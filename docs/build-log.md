# Build log

Decisions taken while building that no ADR covers: what, and why. Newest first. A decision that is hard to reverse gets
an ADR instead.

## 2026-12-28

- **A note keeps what a later version wrote** (ADR 0015). A probe on 1.6 had shown it: after collapsing a note, an unknown repetition of its reminder and
  every unknown field were gone from the file. This had to come before anything new in the format, and before a second app reads it.
- **An early notice rings again at the time itself** (ADR 0016). Only the early one would let the day pass, for the sake of which it was set.
- **The second ring is computed, not written.** The first design let the app set `snoozed` when nobody answered. In the sync folder that step
  would have lost against the value before it, on every pass and every Mac.
- **"Every other night" is a repetition now.** It gave no reminder since 26 December, because the format had no word for it.
- **Upcoming is a part of the Library and no calendar.** The question is "what is next", and the cards answer it with the note itself. Weeks
  and months as a grid would need a second way to show a note.
- **`sticky` reads the pictures, not the app** (F-55). Loaded into the app, the text recognition of macOS takes about 50 MB and keeps most
  of it, more than half of what N-02 allows for everything. The small program reads, answers and ends.
- **The first reading after an update takes over a minute** on the Mac this was built on (73 s), then 0.3 s a picture. macOS prepares its model
  for every new program. On the processor or the graphics chip alone it was no faster, and found nothing. So the search shows what it has at
  once, and copying has a strip with Cancel.
- **What was read is kept in memory only.** A file with the words of all pictures would be one more place with private text, to save a few
  seconds after a launch.
- **"Text recognition" is no longer decided against.** The reason was "one app each has it". For a photo of a bill or a whiteboard in a note, the
  search that finds everything else did not find it.
- **No App Intents and no Spotlight yet.** Both were tried in a small way; what came out is in `context/02-requirements/features.md` § Possible later.
- **A report goes through the browser** (F-56), with two version numbers and nothing else. A form of our own would need network code, and a mail
  address of the owner in a public repository.
- **`scripts/release.sh` makes a draft.** Publishing is the one step that cannot be taken back, so a person does it after opening the copy on
  another Mac.
- **The two programs export no names** (`-no_exported_symbols` in `scripts/build-app.sh`). The bundle was 30 KB over N-04, and nobody loads them as a
  library. It saves 54 KB.
- **`StickyApp` is built for size, `StickyCore` for speed** (`Package.swift`). The bundle was over N-04 again. `-Osize` for the windows and menus saves
  180 KB, and launch, a new note and the idle CPU measure the same.
- **A total needs one unit.** `35k` and `20.000` in one list are most likely 55.000, but a guess about money looks exactly like a result.

## 2026-12-26

- **"Every other night" gives no reminder.** It was read as every night. A repetition of every second day would be a new kind in the
  note format, which earlier versions would read as no repetition. Weeks and weekdays can be every other, as before.
- **This is version 1.6 although it was asked for as 1.5.** 1.5.0 had been given to the shortcuts (F-46) and was installed.
- **Translucent now means "steps back while nobody uses the note"** (F-49). A second setting for each note would have needed a new field
  in the format, for two looks that nobody would want to tell apart: the blur makes what is behind the paper unreadable anyway.
- **Command-Z does not bring back a note right after it was deleted from the desktop** (F-50). The keyboard has gone back to the other
  app, and a strip that kept it would lose the next letter typed there. A click on the strip does it, and Command-Z in the Library.
- **The strip is no undo of the text view.** What is undone is a deletion in the store, by the date it got. A note that was restored
  and deleted again since is another deletion.
- **The line being read stays in place when size, design, paper or width change.** It always did; now a test says so, because it is one
  of the things people complain about elsewhere.
- **The main menu is the list of the shortcuts that can be changed** (F-46). A table beside it would have to be kept in step. A new
  command of a note appears in Settings by itself. The name of its action is what is stored, so an action keeps its name.
- **Keys in use are refused, not taken over.** Taking them over would leave the other command without keys, unseen in a long list.
- **Command-Shift-/ is refused.** AppKit gives it to no menu item, measured on macOS 27 with 88 combinations. All others worked.
- **A Mac repairs two files in the sync folder that do not fit, if they are left over from its own texts.** By the first ADR 0012 the
  note waited for ever. A test with random edits and a careless pretend service found it; a crash between the two files did the same.
- **A date in a state file is rounded and not cut off.** Half of all dates lie just below their millisecond once they were read, so
  every second save made them a millisecond earlier. Sync would have taken that for a change by a person.
- **The sync folder is kept as a path.** A bookmark would follow the folder into the Trash, and the app would go on writing there.
- **A text that sync brings into an open note can be undone there**, as one from `sticky` can. An earlier version is kept as well.
- **In sync a text counts more than a deletion that did not know it, in both directions** (review). A note deleted on a Mac that was
  offline took the text written meanwhile on the other one with it to Recently Deleted, on both.
- **A Mac that lost an image says so in the sync folder** (review). The note waited for ever for a file that nobody had. A list in the
  state tells "lost" from "still on its way".
- **The next time of a repeating reminder is not a person's change** (review). It got the time of now, so a Mac that had been offline
  brought back a reminder that was removed on the other.
- **A lock does not stop a text from another Mac.** It guards against a slip of the hand, and that text was written where the note was
  not locked.

- **Version 1.4 is what stood under "possible later", as far as it can be done.** The owner asked for all of it. Left out: own
  actions in the Shortcuts app (they need Xcode; "Run Shell Script" with `sticky` does the same) and a recording as text
  (macOS has no Vietnamese model that works without the network unless the user has downloaded one).
- **An app without a bundle id is still another app.** The first version took it for one of our own windows, so a note tied to
  Safari would have stayed in front of it.
- **`35.000` is thirty-five thousand in every region.** Many Vietnamese Macs are set to an English region, where `35.000 x 3 =` gave
  105. Nobody writes three zeros as decimals. For `35.500` the line and then the region decide.
- **"Thứ 3-5" is Tuesday and Thursday, "thứ 2-6" Monday to Friday.** That is how class and gym times are written in Vietnam. In
  English a dash between two days is always a range.
- **Choosing an app lifts a note from the desktop to Floating.** On the desktop it would lie under the windows of that app.
- **A copy of the app with its own notes folder ignores the sync folder of the settings** (found by `advisor`). `scripts/measure.sh` runs the
  bundle with the settings of the installed app, and would have put its 20 made-up notes into the owner's sync folder.
- **A calculation that can be misread gives nothing** (review). The first version wrote 10.000 behind `35.000đ - 5.000 x 2 =`. Clock
  times, dates, sums that begin with a percentage, and one sign with two meanings on a line are refused as well.
- **An assistant's tick or added line is an edit of the note**, so that Undo of the person still reaches what was typed before.
- **A note with an app stays while it records, and while its form or file window is open.** In the first version it hid itself with
  the microphone on.
- **The UI test may use the submenus only by resting the pointer.** A click faster than any hand closes the whole menu, also with
  the old "Format" menu, so that is macOS and not the app.
- **The version for the world is the same app, not a second one.** It was already in English for every Mac that is not set to
  Vietnamese. Two apps would mean two notes folders or one that both write to, and everything released twice. What was
  missing was around it: guide, pictures, web page.
- **Diagrams exist in both languages, drawn from one description.** This replaces the decision below to have Vietnamese ones
  only. The fear was two sets that drift apart; now `diagrams.py` stops at a label without English, and `build.py` when the
  two guides differ in a section, a row or a picture.
- **The Vietnamese guide keeps the root address, the English one is at `/en/`.** Links to the root have been given out. The
  README names the English one first.
- **A bare number before "tonight" is an hour from five to eleven.** "9 tonight" was read as 20:00. "Take 2 tonight" counts pills and
  "dinner for 8 tonight" people, and twelve is often a dozen, so those stay as they were.
- **A bare English number after another word is offered both ways** (found in review). The first version also took the number in
  "take 5 tonight" and "Game 7 tonight" for an hour, and lost the day in "at 9 or 10 tomorrow morning". A list of words says
  what counts, but no list is complete, so the usual time of that part of the day stands beside the hour as the alternative.
- **The import panel names the types of RTFD files and folders itself** (found in review). `UTType(filenameExtension: "rtfd")` gives a
  type that no RTFD file has, so notes of Apple Stickies could not be chosen and Import stayed grey. The tests had called the
  function behind the panel. One now compares the types with real files.
- **What is not built stands in one place**, `features.md` § Not built. It was spread over three paragraphs, `GOAL.md` and two
  research documents, which no longer agreed (tables were still "left out").
- **The newest version is installed without asking**, once its checks passed and it is on `main`. The owner asked for this; before,
  each installation waited for a request.
- **Every change reaches `main` through a pull request.** The owner asked for it, to control what goes in. So the owner
  merges. A factory run merges its own, because it works while nobody is there and typing its command is the consent;
  `advisor` and CI are its gates as before. This replaces "The factory works without pull requests" below.
- **GitHub enforces it** with a ruleset on `main`: a pull request, a green `test-and-build`, no force push, no deletion. No
  approval is required, because the owner cannot approve their own pull request. The owner is exempt and may merge without
  a pull request or before CI is done. An agent uses the account of the owner, so GitHub does not stop it either: it goes
  through a pull request unless the owner tells it otherwise for that change.
- **Pull requests get a merge commit, not a squash.** Commits here have one subject each.
- **Five skills came from another collection** (MIT) and were rewritten for this repository: `pr`, `retro`, `wizard`,
  `writing-for-agents`, `improve-codebase-architecture`. The last one needed three more; what it used of them is its
  `VOCABULARY.md`, because the glossary and the ADRs here already do the rest.
- **1.3 takes tables, PDFs, recordings and sharing from Apple Notes, and not its password** (ADR 0009). The owner asked for
  what can be done; a password cannot be done safely with these files.
- **Pasted HTML gets an encoding.** Without one, the parser of macOS drops every letter up to U+00FF, so "Giá" from an app that
  does not name its encoding became "Gi".
- **HTML comes before RTF when it holds a table.** RTF gives its cells as loose lines.
- **A recording is written to the temporary folder and copied when it ends.** After a crash it is lost: an m4a that was never
  finished cannot be played anyway.
- **Light paper covers at least 70 % of a picture, dark paper 50 %.** At 4.5:1 the ink can be read, but a dark photo had made
  the sky paper slate, the yellow one green and the graphite one lifeless. 60, 65 and 70 % were compared side by side; dark
  paper kept its colour at 50 % already.
- **The UI test runs a copy of the app with its own id and its own shortcuts.** The installed app would answer the usual
  shortcuts too, in the owner's own notes, and the order of the Library is a setting that both would share.
- **A picture one pixel wide stopped the app** (found in review). Its size in points was rounded to zero and divided by.
- **Patterned paper was left out of 1.2.** Lines have to sit under the lines of the text and scroll with them, which means
  changing the drawing that F-20 depends on, for something one Mac app sells.
- **A locked note keeps its close button, beside the lock.** The menu of a note has no Close, so a person without a keyboard
  could not close it otherwise.
- **The lock is a rule of the note window, not of the store.** A store that refuses a text would leave words on the screen that
  are not on disk. Only bringing back an earlier version is refused by the store.
- **A picture is measured in cells of its shown size, not in a fixed grid.** Shrunk to 32 x 32, black and white bars became grey
  and the text had 2.5:1. Two reviewers found it; the test with ideal black and white had not.
- **Decoded pictures are not cached between notes.** Each has its own file; a cache would keep those of closed notes.
- **The project's memory is in `.claude/memory/`, in the repository.** The owner wants nothing about it in the global folder.
  The setting that points there needs an absolute path, so it stays in the local settings file.
- **Diagrams have Vietnamese labels, although documents are in English.** The user guide shows the same files, and two sets
  would drift apart. Each picture names its sources.
- **The long guide is one HTML file with its pictures inside**, so that it can be sent and opened without a network. It is
  built from `update-guide/guide.html`. The drawing kit is a personal skill of the owner and is not copied here; the
  finished files do not need it.
- **GitHub Pages serves the long guide and nothing else** (<https://trongvanphan.github.io/sticky-note-macos/>). Serving the
  `docs/` folder would also turn reports and factory records into web pages.
- **Closing a note that is due answers it, like Done.** Before, it came back at every launch. Who closes it has seen it.
- **A note with a reminder is never "empty".** Closing it without text used to remove the reminder without a word.
- **Unit tests never call `becomeKey`, `makeKey` or `activate`.** AppKit reports them to the window server, and the person at
  the Mac lost the words they were typing. Windows get `keyboardCame()` and `keyboardLeft()` instead (`KeyboardUser`).
- **The print step of the UI test runs only with `UI_TEST_PRINT=1`.** The print window looks for printers, so macOS asks
  about the local network once. The owner answers that, not a test. `Info.plist` says in both languages why it asks.
- **A copy for other people is universal** (`build-app.sh --universal`); one for the own Mac is not, which is faster to build.
- **Removing for good spares what the user never saw** (ADR 0007, F-08). A file that another program changed goes to the
  Trash. A deleted note whose file was modified after the deletion gets another 30 days in Recently Deleted instead of being
  opened. A failed copy is now told also while another note cannot be saved, because that old text is really gone.
- **A reminder phrase is understood completely or gives nothing.** "Trừ chủ nhật" or a year that was not read used to be
  dropped in silence, and the form showed a wrong time as understood. In a text without accents, idioms whose letters are
  also ordinary words ("tới nay", "mai mối") no longer count; "tối nay" and "mai mời" are what people type.
- **A damaged UTF-8 file is reported as not imported.** Repairing it would need a second list in the report. It counts as
  UTF-8 when it has more bytes in valid UTF-8 characters than invalid places; older encodings hardly have any.
- **A due reminder is announced once.** The system's notification is scheduled 5 seconds after the time. When the app
  runs, it brings the note forward on time and takes the notification back, so that only the note speaks. When it does
  not run, the notification comes. The note plays a sound only if the user allowed our notifications with sound. That
  sound does not know about Focus.
- **A reminder stays in the file until it has an answer.** After a crash or restart it shows again, marked late.
- **Only the next time of a repeating reminder is scheduled with the system.** While the app stays closed, one
  notification comes, not one per day.
- **The form is a panel of ours, not `NSPopover`.** It needs the keyboard while another app stays active, which is what our
  non-activating panels do.
- **A copy with `STICKY_NOTE_HOME` uses no system notifications.** It has the bundle id of the installed app and would mix
  its notifications with the owner's.
- **Words for dates are formats in the strings files.** Only words that exist in Vietnamese alone (rằm, mùng, Giêng, Chạp)
  and English ordinals are in `ReminderText`.
- **Activation goes back with `yieldActivation` and `activate(from:)`, not with `NSApp.hide`.** Hiding would leave the notes
  in a hidden app, and what macOS does with their windows then is not documented.
- **"Show Spelling and Grammar" is gone.** Its panel hides while another app is active, which is nearly always. Suggestions
  are in the context menu, and "Check Document Now" goes to the next mistake.
- **The context menu keeps Transformations.** Making words upper case is something the user asks for, unlike a
  substitution while typing (F-20).
- **Why N-02 gave 106 to 113 MB one day and 71 MB on others: the display.** The same build with 20 notes, twice each: 69 and 70 MB at 1x, 93 and
  94 MB when the windows were told that they are on a 2x display. The difference is pixels (17 MB of IOSurface, 4 MB of CG raster data).
  The rest up to 113 MB was not reproduced. It is no leak and was not new in 1.6: 1.3.0 has 69 MB at 1x. Of the heap, 53 MB are taken and 16 MB used;
  the gaps are left from building 20 windows at launch, and asking malloc to give them back changed nothing. The five pictures cost 9 MB, and one
  open note without a picture makes 21 MB in all. The budget stays as it is; `measure.sh` now names the displays.

## 2026-12-25

- **An emptied note is kept if it has earlier versions**, even if they are only the first letters of a new note that was
  given up. An "Empty Note" too many in Recently Deleted is better than a lost text. For the same reason a text that goes
  completely is always copied, also a short one (ADR 0007).
- **The Backspace rule for input methods uses the times of the events, not who sent them.** Key remappers and remote control
  send Backspaces for a person too. Events without a time never trigger the rule.
- **Baselines are rounded up.** Rounded to the nearest point, `Ẫ` stood up to 0.7 pt out of its line at some sizes between 15
  and 25 pt. The default size does not change.
- **"Paste as Plain Text" no longer turns `- [ ]` or the bullets of other apps into lists.** Characters only means that. The
  ordinary Paste still does it.
- **A service is found by the bundle id**, not by `NSPortName` (seen in the names a test app registered), so the name in
  Info.plist follows the documentation and nothing depends on it.
- **PDF export runs the print operation** instead of drawing pages itself, so that both have the same page breaks.
- **The factory works without pull requests.** (Replaced on 2026-12-26.) An item is a branch; CI runs on every pushed
  branch, and `main` is fast-forwarded to it when CI is green. With one developer a pull request adds a step and no reader.
- **The factory does not install the app.** It would replace the copy the owner is writing in.
- **`reviewer` cannot edit.** `memory: project` gives an agent Write and Edit, so its definition takes them away again.
- **The deny rule for the notes folder matches any shell command that names it**, not only `rm`. The cost is that a
  search for that path has to use another word.
- **`settings.json` has no allow rule for `git status`, `log` or `diff`.** Claude Code runs their read-only forms without
  asking. A rule such as `git log *` would only add the forms that write a file.
- **Budgets are not measured in CI.** Shared runners are too noisy for 50 ms, and the numbers are defined for a Mac in
  use.
- **Launch time is the median of three launches, a new note the slowest of three.** After a build, macOS checks the new
  binary on its first launch, which is not our time. The first note after a quiet spell is slower too, but that one is
  what a person feels.
- **A megabyte is 1,000,000 bytes** in the budgets, as in Finder. It is the stricter reading.
- **`measure.sh` runs the binary inside the bundle** instead of using `open`, so that the environment reaches it and the
  pid is known. It stops that copy with a signal: quitting by bundle id would also quit the owner's copy.
- **`build-app.sh` deletes the old bundle first** and moves the new one into place last. A failed build leaves nothing
  that could be installed or measured by mistake.
- **`CFBundleVersion` equals the version.** Nothing reads a separate build number while there is no updater.
- **`install.sh` asks the app to quit through `NSRunningApplication`.** AppleScript would need the Automation permission.
- **The icon is drawn by a script**, on a dark plate so that the yellow note keeps its edge on light and dark
  desktops. 16 and 32 pixels have their own simpler drawing. It copies the paper colours, because a script cannot import
  the package.
- **CI names `macos-26`** instead of `macos-latest`, so that a new Xcode arrives with a commit.
