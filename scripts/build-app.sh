#!/bin/bash
# Builds dist/Sticky Note.app from a release build and signs it ad hoc (ADR 0005).
# SIGN_IDENTITY: signs for other people's Macs with that certificate instead (docs/release.md).
# --universal: for Intel Macs too, as a copy for other people must be. Otherwise only for the Mac it is built on.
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

# The app, and the command and MCP server (ADR 0010), which lies in Helpers as `sticky`.
products=(StickyNote StickyCommand)
# No program loads ours as a library. Without exported names, the linker leaves out what nothing calls (N-04).
build=(scripts/swift.sh build -c release -Xlinker -no_exported_symbols)
if [[ "${1:-}" == --universal ]]; then
  for arch in arm64 x86_64; do
    # A folder for each, because one build locks the other out of a shared one.
    one=("${build[@]}" --triple "$arch-apple-macosx14.0" --scratch-path ".build/$arch")
    for product in "${products[@]}"; do
      "${one[@]}" --product "$product"
      cp "$("${one[@]}" --show-bin-path 2>/dev/null)/$product" "$work/$product-$arch"
    done
  done
  for product in "${products[@]}"; do lipo -create "$work/$product-arm64" "$work/$product-x86_64" -output "$work/$product"; done
else
  for product in "${products[@]}"; do
    "${build[@]}" --product "$product"
    cp "$("${build[@]}" --show-bin-path 2>/dev/null)/$product" "$work/$product"
  done
fi

contents="$work/Sticky Note.app/Contents"
mkdir -p "$contents/MacOS" "$contents/Helpers" "$contents/Resources"
cp "$work/StickyNote" "$contents/MacOS/StickyNote"
cp "$work/StickyCommand" "$contents/Helpers/sticky"
strip "$contents/MacOS/StickyNote" "$contents/Helpers/sticky"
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
# From the inside out: the signature of the bundle covers that of the command.
sign=(codesign --force --sign "${SIGN_IDENTITY:--}")
# Apple notarizes only what has the hardened runtime and a time stamp.
if [[ -n "${SIGN_IDENTITY:-}" ]]; then sign+=(--options runtime --timestamp); fi
"${sign[@]}" --identifier io.github.trongvanphan.sticky-note.command "$contents/Helpers/sticky"
if [[ -n "${SIGN_IDENTITY:-}" ]]; then sign+=(--entitlements Resources/StickyNote.entitlements); fi
"${sign[@]}" "$work/Sticky Note.app"
codesign --verify --strict "$work/Sticky Note.app"

mv "$work/Sticky Note.app" "$app"
echo "Built $app, version $version, $(lipo -archs "$app/Contents/MacOS/StickyNote")"
