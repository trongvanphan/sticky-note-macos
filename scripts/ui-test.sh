#!/bin/bash
# Drives the built app with real input for about a minute. Hands off the mouse and keyboard while it runs.
# Uses a temporary notes folder. Pictures go to dist/ui-test/.
set -euo pipefail
cd "$(dirname "$0")/.."
app="dist/Sticky Note.app/Contents/MacOS/StickyNote"
[[ -x "$app" ]] || { echo "Build the app first: scripts/build-app.sh" >&2; exit 2; }
mkdir -p .build/ui-test dist/ui-test
if [[ Tests/UI/main.swift -nt .build/ui-test/ui-test ]]; then
  xcrun swiftc -swift-version 5 -suppress-warnings -o .build/ui-test/ui-test Tests/UI/main.swift
fi
home="$(mktemp -d)"
trap 'rm -rf "$home"' EXIT
.build/ui-test/ui-test "$PWD/$app" "$home" "$PWD/dist/ui-test"
