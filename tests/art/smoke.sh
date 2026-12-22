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
echo "LOOK TEST OK"
