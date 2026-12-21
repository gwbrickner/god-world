#!/usr/bin/env bash
# Boot the sim headless, wait for the main scene's ready marker and require a
# clean exit with no engine or script errors in the log.
set -uo pipefail

GODOT="${GODOT:-godot}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
LOG="$(mktemp)"
trap 'rm -f "$LOG"' EXIT

# --quit-after is a backstop so a scene that never reaches the marker exits
# fast (the marker check then fails) instead of waiting for the timeout.
timeout 120 "$GODOT" --headless --path "$ROOT/sim" --quit-after 600 -- --smoke-test >"$LOG" 2>&1
status=$?
cat "$LOG"

fail() { echo "SMOKE FAIL: $*" >&2; exit 1; }
[ "$status" -eq 124 ] && fail "timed out after 120s"
[ "$status" -ne 0 ] && fail "godot exited with status $status"
grep -qE '(^|[^A-Z_])(ERROR|SCRIPT ERROR|USER ERROR):' "$LOG" && fail "errors in log"
grep -q 'smoke-test: main scene ready' "$LOG" || fail "ready marker missing"
echo "SMOKE OK"
