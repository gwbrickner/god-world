#!/usr/bin/env bash
# The soak test: 10 game days headless, invariants checked every game hour.
set -uo pipefail

GODOT="${GODOT:-godot}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
# 240 saves wait for the disk 240 times, so save to memory where there's a RAM
# disk (22 s became 4 s). What gets checked is the same.
if [ -w /dev/shm ]; then TMP="$(mktemp -d -p /dev/shm)"; else TMP="$(mktemp -d)"; fi
trap 'rm -rf "$TMP"' EXIT

fail() { echo "SOAK FAIL: $*" >&2; exit 1; }

timeout 300 "$GODOT" --headless --path "$ROOT/sim" -s "$ROOT/tests/sim/soak.gd" -- "$TMP/saves" >"$TMP/log" 2>&1
status=$?
cat "$TMP/log"
[ "$status" -eq 124 ] && fail "timed out after 300s"
[ "$status" -ne 0 ] && fail "exited with status $status"
grep -qE '(^|[^A-Z_])(ERROR|SCRIPT ERROR|USER ERROR):' "$TMP/log" && fail "errors in log"
grep -q '^soak: 14400 ticks, 240 checks and reloads' "$TMP/log" || fail "didn't run all 10 days"
echo "SOAK OK"
