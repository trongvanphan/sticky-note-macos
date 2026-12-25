# Build log

Decisions taken while building that no ADR covers: what, and why. Newest first. A decision that is hard to reverse gets
an ADR instead.

## 2026-12-26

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

## 2026-12-25

- **The factory works without pull requests.** An item is a branch; CI runs on every pushed branch, and `main` is
  fast-forwarded to it when CI is green. With one developer a pull request adds a step and no reader.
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
