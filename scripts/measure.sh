#!/bin/bash
# Measures N-01 to N-05 (context/02-requirements/non-functional.md) on the built app, with 20 generated notes in a
# temporary folder. The notes are on your screen for about half a minute. Your own notes and a running copy are left alone.
#     scripts/measure.sh [path of the app, default dist/Sticky Note.app]
# Exit code: 0 all budgets met, 1 a budget missed, 2 nothing measured.
set -euo pipefail
cd "$(dirname "$0")/.."

app="${1:-dist/Sticky Note.app}"
binary="$app/Contents/MacOS/StickyNote"
notes=20
launches=3
new_notes=3

fail() { echo "error: $*" >&2; exit 2; }
[[ -x "$binary" ]] || fail "$app is missing. Build it with scripts/build-app.sh."

work="$(mktemp -d "${TMPDIR:-/tmp}/sticky-measure.XXXXXX")"
# Inside: the daily copies lie beside the notes folder.
home="$work/home"
pid=""
stop() {
  [[ -n "$pid" ]] || return 0
  kill "$pid" 2>/dev/null || true
  for _ in {1..30}; do kill -0 "$pid" 2>/dev/null || break; sleep 0.1; done
  kill -9 "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  pid=""
}
trap 'stop; rm -rf "$work"' EXIT
trap 'exit 2' INT TERM

papers=(yellow peach pink lilac sky mint sand graphite)
mkdir -p "$home/notes" "$home/attachments"
# Every fourth note has a picture of the largest size the app stores (F-28).
picture="$home/picture.png"
sips -Z 1600 docs/images/hero.png --out "$picture" > /dev/null || fail "the sample picture could not be made"
for ((i = 0; i < notes; i++)); do
  id="$(uuidgen)"
  row=$((i / 5))
  cat > "$home/notes/$id.md" <<MD
**Ghi chú số $i** về buổi họp sáng thứ hai
- [x] Call the *printer* shop
- [ ] Mua cà phê, sữa và ==bánh mì== 🥖
  - [ ] ~~two~~ three loaves
- [ ] Read [the guide](https://example.com/guide/$i)

The quick brown fox jumps over the lazy dog, and then it writes a second sentence so that the line wraps.
MD
  extra=""
  if ((i % 4 == 0)); then
    cp "$picture" "$home/attachments/$id.png"
    extra=", \"picture\": \"$id.png\""
  fi
  cat > "$home/notes/$id.json" <<JSON
{ "version": 2, "id": "$id", "created": "2026-01-01T08:00:00Z", "modified": "2026-01-01T09:00:00Z",
  "paper": "${papers[i % 8]}", "layer": "desktop", "isOpen": true, "isCollapsed": false, "isTranslucent": false,
  "frame": {"x": $((20 + i % 5 * 276)), "y": $((20 + row * 200)), "width": 260, "height": 240}, "fontSize": 14, "deleted": null$extra }
JSON
done

# wait_for <name> <count>: waits until the app has printed <count> lines `<name>=<number>`.
wait_for() {
  local tries
  for ((tries = 0; tries < 100; tries++)); do
    [[ "$(grep -cE "^$1=[0-9]+(\.[0-9]+)?$" "$home/out" || true)" -lt "$2" ]] || return 0
    kill -0 "$pid" 2>/dev/null || { tail -5 "$home/err" >&2; fail "the app ended before it printed $1"; }
    sleep 0.1
  done
  tail -5 "$home/err" >&2
  fail "no $1 from the app within 10 s (is stdout flushed after each line? a file is block-buffered)"
}
values() { sed -nE "s/^$1=([0-9]+(\.[0-9]+)?)$/\1/p" "$home/out"; }
cpu_seconds() { # ps prints [hours:]minutes:seconds.hundredths, and nothing when the process is gone
  { ps -o cputime= -p "$pid" || true; } | awk -F: '{ s = 0; for (i = 1; i <= NF; i++) s = s * 60 + $i; print s }'
}

# N-01. The first launch after a build is slower because macOS checks the new binary, so the median counts.
launch_values=""
for ((n = 1; n <= launches; n++)); do
  stop
  : > "$home/out"
  STICKY_NOTE_HOME="$home" STICKY_NOTE_MEASURE=1 "$binary" > "$home/out" 2> "$home/err" &
  pid=$!
  wait_for launch_ms 1
  launch_values+="$(values launch_ms | head -1) "
done
launch="$(tr ' ' '\n' <<< "$launch_values" | grep . | sort -n | sed -n "$(((launches + 1) / 2))p")"

# N-02, then N-03, on the last copy, with nothing happening.
sleep 5
# A note has four times the pixels on a sharp display, and 20 of them about 25 MB more.
# shellcheck disable=SC2016 # JavaScript's $, not the shell's
scales="$(osascript -l JavaScript -e 'ObjC.import("AppKit"); $.NSScreen.screens.js.map(s => s.backingScaleFactor + "x").join(" ")' || echo unknown)"
footprint_bytes="$(footprint --noCategories -f bytes -p "$pid" | sed -nE 's/.*Footprint: ([0-9]+) B.*/\1/p' | head -1 || true)"
[[ -n "$footprint_bytes" ]] || fail "footprint gave no number for process $pid"
cpu_before="$(cpu_seconds)"
sleep 10
cpu_after="$(cpu_seconds)"
[[ -n "$cpu_before" && -n "$cpu_after" ]] || fail "the app ended while it was idle"

# N-04.
size_bytes="$(find "$app" -type f -exec stat -f %z {} + | awk '{ s += $1 } END { print s }')"

# N-05. The slowest counts: the first note after a quiet spell is the one a person waits for.
for ((n = 1; n <= new_notes; n++)); do
  # shellcheck disable=SC2016 # JavaScript's $, not the shell's
  osascript -l JavaScript -e 'ObjC.import("Foundation")
    $.NSDistributedNotificationCenter.defaultCenter.postNotificationNameObjectUserInfoDeliverImmediately(
      "io.github.trongvanphan.sticky-note.measure.new", $(), $(), true)' > /dev/null
  wait_for new_note_ms "$n"
done
new_note_values="$(values new_note_ms | tr '\n' ' ')"
new_note="$(values new_note_ms | sort -n | tail -1)"

missed=0
row() { # id, what, value, unit, budget, compare (<= or <), detail
  local result=pass
  awk -v v="$3" -v b="$5" -v c="$6" 'BEGIN { exit !(c == "<" ? v < b : v <= b) }' || { result=FAIL; missed=1; }
  printf '%-5s %-22s %10s %-3s %8s %-4s %s\n' "$1" "$2" "$3" "$4" "$6 $5" "$result" "$7"
}
per() { awk -v v="$1" -v d="$2" 'BEGIN { printf "%.2f", v / d }'; }
printf '%-5s %-22s %10s %-3s %8s\n' Id Measured Value "" Budget
row N-01 "launch" "$launch" ms 500 "<=" "median of $launch_values"
row N-02 "memory after 5 s" "$(per "$footprint_bytes" 1000000)" MB 80 "<=" "physical footprint, displays: $scales"
row N-03 "CPU while idle" "$(awk -v a="$cpu_before" -v b="$cpu_after" 'BEGIN { printf "%.2f", (b - a) / 10 * 100 }')" % 0.5 "<" "over 10 s"
row N-04 "app bundle" "$(per "$size_bytes" 1000000)" MB 5 "<=" ""
row N-05 "new note" "$new_note" ms 50 "<=" "slowest of $new_note_values"
exit "$missed"
