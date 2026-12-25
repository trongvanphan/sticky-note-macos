#!/bin/bash
# Builds the app, replaces the copy in /Applications and opens it. Your notes are not touched.
set -euo pipefail
cd "$(dirname "$0")/.."

id="io.github.trongvanphan.sticky-note"
target="/Applications/Sticky Note.app"
new="/Applications/.Sticky Note.new.app"

if [[ -e "$target" ]]; then
  found="$(plutil -extract CFBundleIdentifier raw "$target/Contents/Info.plist" 2>/dev/null || true)"
  if [[ "$found" != "$id" ]]; then
    echo "error: $target is another app (${found:-no bundle id}). Move it away first." >&2
    exit 1
  fi
fi

scripts/build-app.sh

# Prints how many copies run, after asking each to quit when the argument is "quit". This is the same request as the
# Quit command, so the app saves first. It needs no Automation permission, unlike AppleScript's `tell application`.
running() {
  osascript -l JavaScript - "$id" "${1:-count}" <<'JS'
ObjC.import('AppKit')
function run([id, action]) {
  const apps = $.NSRunningApplication.runningApplicationsWithBundleIdentifier(id)
  for (let i = 0; i < apps.count; i++) if (action === 'quit') apps.objectAtIndex(i).terminate
  return apps.count
}
JS
}

if [[ "$(running quit)" != 0 ]]; then
  echo "Waiting for the running copy to quit"
  deadline=$((SECONDS + 10))
  until [[ "$(running)" == 0 ]]; do
    if ((SECONDS >= deadline)); then
      echo "error: Sticky Note is still running after 10 s. Quit it yourself, then run this again." >&2
      exit 1
    fi
    sleep 0.2
  done
fi

# Copied beside the target first, so that a failed copy leaves the installed app as it was.
trap 'rm -rf "$new"' EXIT
rm -rf "$new"
ditto "dist/Sticky Note.app" "$new"
codesign --verify --strict "$new"
rm -rf "$target"
mv "$new" "$target"
open "$target"
echo "Installed $target, version $(plutil -extract CFBundleShortVersionString raw "$target/Contents/Info.plist")"
