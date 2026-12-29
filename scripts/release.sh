#!/bin/bash
# Makes the copy that other people download, and puts it on GitHub as a draft: for both kinds of processor, signed with a
# Developer ID and notarized by Apple. For the owner only. What it needs, and how to get it: docs/release.md.
# --check: only says what is missing.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $# == 0 || "$*" == --check ]] || { echo "usage: scripts/release.sh [--check]" >&2; exit 2; }

profile="sticky-note"
version="$(tr -d '[:space:]' < VERSION)"
notes="docs/releases/$version.md"
app="dist/Sticky Note.app"
zip="dist/Sticky-Note-$version.zip"
export GH_HOST=github.com

missing=0
need() { echo "missing: $1" >&2; missing=1; }

identity="$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: .*\)"$/\1/p' | head -n 1)"
[[ -n "$identity" ]] || need "a Developer ID Application certificate in the keychain (docs/release.md, step 2)"
# This asks Apple, so it also shows that the password still works.
xcrun notarytool history --keychain-profile "$profile" > /dev/null 2>&1 || need "the notarytool profile '$profile' (docs/release.md, step 3)"
gh auth status --hostname "$GH_HOST" > /dev/null 2>&1 || need "gh, signed in to $GH_HOST (docs/release.md, step 3)"
[[ -f "$notes" ]] || need "$notes, the text of the release"
git fetch --quiet origin main --tags
[[ -z "$(git status --porcelain)" ]] || need "a checkout without uncommitted changes"
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] || need "the newest main: git switch main && git pull"
if git rev-parse --quiet --verify "refs/tags/v$version" > /dev/null; then need "a new number in VERSION: v$version is out already"; fi
if gh release view "v$version" > /dev/null 2>&1; then need "no other release v$version: delete the draft on GitHub, or raise VERSION"; fi
((missing == 0)) || exit 1
[[ "${1:-}" != --check ]] || { echo "Ready to release $version"; exit 0; }

# The tag has to name the source of this very build, also when somebody works in this folder while Apple checks.
commit="$(git rev-parse HEAD)"
unchanged() {
  [[ "$(git rev-parse HEAD)" == "$commit" && -z "$(git status --porcelain)" ]] ||
    { echo "error: this checkout changed since the build began. Nothing was released; run this again." >&2; exit 1; }
}

SIGN_IDENTITY="$identity" scripts/build-app.sh --universal
unchanged
rm -f "$zip"
ditto -c -k --keepParent "$app" "$zip"

echo "Apple is checking it. That takes a few minutes, sometimes longer."
answer="$(xcrun notarytool submit "$zip" --keychain-profile "$profile" --wait --output-format json)" ||
  { echo "error: Apple did not take it: $answer" >&2; exit 1; }
status="$(plutil -extract status raw - <<< "$answer")"
if [[ "$status" != Accepted ]]; then
  echo "error: Apple answered '$status'. Its reasons:" >&2
  xcrun notarytool log "$(plutil -extract id raw - <<< "$answer")" --keychain-profile "$profile" >&2
  exit 1
fi

# The answer goes into the app, so that it opens on a Mac without a network too, and the app is packed again.
xcrun stapler staple "$app"
spctl --assess --type execute --verbose "$app"
rm -f "$zip"
ditto -c -k --keepParent "$app" "$zip"

unchanged
gh release create "v$version" "$zip" --draft --target "$commit" --title "Sticky Note $version" --notes-file "$notes"
echo "Nobody sees the draft yet. Download it from that page on another Mac, open it, and only then press Publish."
