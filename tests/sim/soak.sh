#!/usr/bin/env bash
# The soak tests, side by side: 10 game days (soak.gd), and a game day at each
# speed plus one of speed changes (soak_speeds.gd). Both check the invariants
# every game hour.
set -uo pipefail

GODOT="${GODOT:-godot}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
# Hundreds of saves wait for the disk every time, so save to memory where there's
# a RAM disk (22 s became 4 s). What gets checked is the same.
if [ -w /dev/shm ]; then TMP="$(mktemp -d -p /dev/shm)"; else TMP="$(mktemp -d)"; fi
trap 'rm -rf "$TMP"' EXIT

fail() { echo "SOAK FAIL: $*" >&2; exit 1; }

soak() { # <name> <the line it has to print>
  local log="$TMP/$1.log" status
  timeout 300 "$GODOT" --headless --path "$ROOT/sim" -s "$ROOT/tests/sim/$1.gd" -- "$TMP/$1" >"$log" 2>&1
  status=$?
  cat "$log"
  [ "$status" -eq 124 ] && fail "$1 timed out after 300s"
  [ "$status" -ne 0 ] && fail "$1 exited with status $status"
  grep -qE '(^|[^A-Z_])(ERROR|SCRIPT ERROR|USER ERROR):' "$log" && fail "errors in the log of $1"
  grep -q "$2" "$log" || fail "$1 didn't run every day"
}

soak soak '^soak: 14400 ticks, 240 checks and reloads' &
days=$!
soak soak_speeds '^speeds: 5760 ticks, 96 checks' &
speeds=$!
soak soak_famine '^famine: 5760 ticks, 96 checks' &
famine=$!
wait "$days"
days_status=$?
wait "$famine"
famine_status=$?
wait "$speeds" && [ "$days_status" -eq 0 ] && [ "$famine_status" -eq 0 ] || exit 1
echo "SOAK OK"
