---
name: run-app
description: Runs a development copy of Sticky Note with its own notes folder, renders pictures of notes and windows, reads its output and logs, and stops it. Use when asked to run, start, try or screenshot the app, to see a change work, to reproduce a bug, or to check an acceptance marked A. Always use it instead of starting the binary or the bundle directly, because the owner's real notes are on this machine.
---

# Run the app

The owner's own copy may be running, with real notes. A development copy gets its own folder and is stopped by its pid.

## First choice: pictures

`scripts/render.sh` draws sample notes and windows to `dist/render/*.png`. No window appears and no permission is
needed. Open the files with the Read tool. This is enough for most questions about looks.

## Start a copy

From the repository root:

```bash
scripts/swift.sh build
mkdir -p dist/run/home/notes
STICKY_NOTE_HOME="$PWD/dist/run/home" .build/debug/StickyNote > dist/run/log 2>&1 &
echo $! > dist/run/pid
sleep 2; kill -0 "$(cat dist/run/pid)" && cat dist/run/log
```

`dist/` is ignored by git. If the process is gone, the log says why. "In use" means that an earlier copy still holds
the folder.

- **Start with notes**: before starting, write `dist/run/home/notes/<uuidgen>.md` in the form of
  `context/04-data/note-format.md`. A body without a `.json` file gets the default state.
- **Translations, icon, release speed**: the debug binary has none of them. Run `scripts/build-app.sh` and start
  `"dist/Sticky Note.app/Contents/MacOS/StickyNote"` in the same way. Add `-AppleLanguages '(vi)'` for Vietnamese. This
  copy shares its settings with the installed app, so do not change any in its Settings window.
- Do not use `open`. It does not pass `STICKY_NOTE_HOME`, and the copy would use the real notes.
- Global shortcuts may reach the owner's copy instead of yours. Use the menu bar item, or say that you did not check them.

## Look

- What the user would see on disk: `dist/run/home/notes/`. Text is there within a second (N-10).
- Output: `dist/run/log`. System log: `/usr/bin/log show --last 5m --predicate "processID == $(cat dist/run/pid)"`.
- Memory: `footprint -p "$(cat dist/run/pid)"`. Budgets: `scripts/measure.sh`.
- `screencapture` needs the Screen Recording permission. Without it the picture shows the desktop and no windows. It also
  shows whatever else the owner has open: capture one window or a region, and never commit such a picture.

Clicking, typing and dragging need a person or an automation permission. If you have neither, report the behaviour as
not checked.

## Stop

```bash
kill "$(cat dist/run/pid)" && rm dist/run/pid
```

Wait a second after the last change so that it is saved. To start over, delete `dist/run/home` and `dist/run/home Copies`, and nothing else. Stop
the copy before you finish, also when something failed.
