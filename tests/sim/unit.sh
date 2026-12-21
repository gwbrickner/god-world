#!/usr/bin/env bash
# Run the GUT tests in tests/sim/ headless.
set -uo pipefail

GODOT="${GODOT:-godot}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TEST_DIR="${1:-$ROOT/tests/sim}"
LOG="$(mktemp)"
trap 'rm -f "$LOG"' EXIT

fail() { echo "UNIT FAIL: $*" >&2; exit 1; }

# GUT finds its own classes through the project's class cache, which a fresh
# checkout doesn't have until the project is imported once.
# Godot 4.7.2 aborts at the end of the first import after a GDExtension is added
# to a project that was imported without it. The next import is clean, so try
# twice.
import() { timeout 120 "$GODOT" --headless --path "$ROOT/sim" --import >"$LOG" 2>&1; }
import || import || { cat "$LOG"; fail "import failed twice"; }

timeout 300 "$GODOT" --headless --path "$ROOT/sim" -s res://addons/gut/gut_cmdln.gd \
  -gdir="$TEST_DIR" -gexit -gdisable_colors >"$LOG" 2>&1
status=$?
cat "$LOG"

[ "$status" -eq 124 ] && fail "timed out after 300s"
[ "$status" -ne 0 ] && fail "GUT exited with status $status"
# GUT 9.6.1 exits 0 when a test script doesn't parse, and when no test ran.
grep -qE 'Parse Error|Failed to load script' "$LOG" && fail "a script failed to load"
grep -q 'Nothing was run' "$LOG" && fail "no tests ran"
grep -q 'All tests passed' "$LOG" || fail "no pass summary"
echo "UNIT OK"
