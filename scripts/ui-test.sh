#!/bin/bash
# Drives the built app with real input for about two minutes. Hands off the mouse and keyboard while it runs.
# Uses a temporary notes folder, and a copy of the app with an id of its own, so that it does not touch the settings of the
# installed app. Pictures go to dist/ui-test/.
set -euo pipefail
cd "$(dirname "$0")/.."
built="dist/Sticky Note.app"
[[ -x "$built/Contents/MacOS/StickyNote" ]] || { echo "Build the app first: scripts/build-app.sh" >&2; exit 2; }
mkdir -p .build/ui-test dist/ui-test
if [[ Tests/UI/main.swift -nt .build/ui-test/ui-test ]]; then
  xcrun swiftc -swift-version 5 -suppress-warnings -o .build/ui-test/ui-test Tests/UI/main.swift
fi
id=local.sticky-note-ui-test
work="$(mktemp -d)"
# Inside: the daily copies lie beside the notes folder.
home="$work/home"
mkdir "$home"
trap 'rm -rf "$work"; defaults delete "$id" > /dev/null 2>&1 || true' EXIT
defaults delete "$id" > /dev/null 2>&1 || true
app="$PWD/.build/ui-test/Sticky Note.app"
rm -rf "$app"
cp -R "$built" "$app"
plutil -replace CFBundleIdentifier -string "$id" "$app/Contents/Info.plist"
codesign --force --sign - "$app" 2> /dev/null
.build/ui-test/ui-test "$app/Contents/MacOS/StickyNote" "$home" "$PWD/dist/ui-test"
