#!/usr/bin/env bash
# Import the look test and load its scene headless, with no engine, script or
# shader errors in the log. There is no graphics card in CI, so no pictures.
set -uo pipefail

GODOT="${GODOT:-godot}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
LOG="$(mktemp)"
trap 'rm -f "$LOG"' EXIT

fail() { cat "$LOG"; echo "LOOK TEST FAIL: $*" >&2; exit 1; }

run() { # <what> <godot arguments...>
  local what="$1" status
  shift
  timeout 120 "$GODOT" --headless --path "$ROOT/art/look_test" "$@" >"$LOG" 2>&1
  status=$?
  [ "$status" -eq 124 ] && fail "$what timed out after 120s"
  [ "$status" -ne 0 ] && fail "$what: godot exited with status $status"
  grep -qE '(^|[^A-Z_])([A-Z]+ )?ERROR:' "$LOG" && fail "$what: errors in log"
  return 0
}

run "import" --import
run "scene" --quit-after 5
grep -q 'look-test: scene ready' "$LOG" || fail "ready marker missing"
run "village" --quit-after 5 -- --village
grep -q 'look-test: scene ready' "$LOG" || fail "ready marker missing in the village"
run "small village" --quit-after 5 -- --small-village
grep -q 'look-test: scene ready' "$LOG" || fail "ready marker missing in the small village"
for day in wedding small_wedding after festival funeral farewell gifts strike felling stars; do
  run "$day" --quit-after 5 -- --day=$day
  grep -q 'look-test: scene ready' "$LOG" || fail "ready marker missing in the $day"
done
run "contact sheets" res://sheet.tscn --quit-after 5
grep -q 'sheet: ready' "$LOG" || fail "ready marker missing in the contact sheets"
run "first day" res://first_day.tscn --quit-after 5
grep -q 'first-day: scene ready' "$LOG" || fail "ready marker missing in the first day"
run "first night" res://first_day.tscn --quit-after 5 -- --night
grep -q 'first-day: scene ready' "$LOG" || fail "ready marker missing in the first night"
run "icons" -s icon_sheet.gd
grep -q 'icons: ready' "$LOG" || fail "ready marker missing in the icons"
run "windows" res://windows.tscn --quit-after 60
grep -q 'windows: ready' "$LOG" || fail "ready marker missing in the windows"
run "slide show" res://slideshow.tscn --quit-after 5
grep -q 'slideshow: ready' "$LOG" || fail "ready marker missing in the slide show"
run "movements" res://moves.tscn --quit-after 5
grep -q 'moves: ready' "$LOG" || fail "ready marker missing in the movements"
run "deposits" res://deposits.tscn --quit-after 5
grep -q 'deposits: ready' "$LOG" || fail "ready marker missing in the deposits"
run "small life" res://life.tscn --quit-after 5
grep -q 'life: ready' "$LOG" || fail "ready marker missing in the small life"
run "streams and floods" res://inland.tscn --quit-after 5
grep -q 'inland: ready' "$LOG" || fail "ready marker missing in the streams and floods"
echo "LOOK TEST OK"
