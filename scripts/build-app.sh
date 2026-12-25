#!/bin/bash
# Builds dist/Sticky Note.app from a release build and signs it ad hoc (ADR 0005).
# The bundle is put together in a temporary folder and moved into place only after every check has passed.
set -euo pipefail
cd "$(dirname "$0")/.."

app="dist/Sticky Note.app"
# Gone before anything else, so that a failed build cannot be mistaken for a good one.
rm -rf "$app"
mkdir -p dist
work="$(mktemp -d dist/.build-app.XXXXXX)"
trap 'rm -rf "$work"' EXIT
trap 'echo "error: no app was made (scripts/build-app.sh, line $LINENO)" >&2' ERR

version="$(tr -d '[:space:]' < VERSION)"
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "error: no app was made: VERSION holds '$version', expected three numbers such as 0.1.0" >&2
  exit 1
fi

scripts/swift.sh build -c release --product StickyNote
binary="$(scripts/swift.sh build -c release --product StickyNote --show-bin-path 2>/dev/null)/StickyNote"

contents="$work/Sticky Note.app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
cp "$binary" "$contents/MacOS/StickyNote"
strip "$contents/MacOS/StickyNote"
cp Resources/AppIcon.icns "$contents/Resources/"
cp Resources/Info.plist "$contents/"
plutil -replace CFBundleShortVersionString -string "$version" "$contents/Info.plist"
plutil -replace CFBundleVersion -string "$version" "$contents/Info.plist"
plutil -lint -s "$contents/Info.plist"

for strings in Resources/*.lproj; do
  [[ -d "$strings" ]] || continue
  cp -R "$strings" "$contents/Resources/"
done
# A broken strings file would show English to everyone without any other sign.
find "$contents/Resources" -name '*.strings' -print0 | xargs -0 -n 1 plutil -lint -s

xattr -cr "$work/Sticky Note.app"
codesign --force --sign - "$work/Sticky Note.app"
codesign --verify --strict "$work/Sticky Note.app"

mv "$work/Sticky Note.app" "$app"
echo "Built $app, version $version, $(lipo -archs "$app/Contents/MacOS/StickyNote")"
