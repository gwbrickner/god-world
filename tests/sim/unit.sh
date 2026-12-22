#!/usr/bin/env bash
# Run the GUT tests in tests/sim/ headless, half of the files at a time in two runs
# side by side.
set -uo pipefail

GODOT="${GODOT:-godot}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TEST_DIR="${1:-$ROOT/tests/sim}"
LOGS="$(mktemp -d)"
trap 'rm -rf "$LOGS"' EXIT

fail() { echo "UNIT FAIL: $*" >&2; exit 1; }

# GUT finds its own classes through the project's class cache, which a fresh
# checkout doesn't have until the project is imported once.
# Godot 4.7.2 aborts at the end of the first import after a GDExtension is added
# to a project that was imported without it. The next import is clean, so try
# twice.
import() { timeout 120 "$GODOT" --headless --path "$ROOT/sim" --import >"$LOGS/import" 2>&1; }
import || import || { cat "$LOGS/import"; fail "import failed twice"; }

# Every other file goes to the second run.
halves=("" "")
count=0
for file in "$TEST_DIR"/test_*.gd; do
  [ -e "$file" ] || fail "no tests in $TEST_DIR"
  halves[count % 2]+="${halves[count % 2]:+,}$file"
  count=$((count + 1))
done

# Each run has its own user:// folder, since some files use the same names in it.
run() { # <number> <files, with commas between them>
  XDG_DATA_HOME="$LOGS/data$1" timeout 300 "$GODOT" --headless --path "$ROOT/sim" -s res://addons/gut/gut_cmdln.gd \
    -gpre_run_script="$ROOT/tests/sim/same_luck.gd" -gtest="$2" -gexit -gdisable_colors >"$LOGS/$1" 2>&1
  echo $? >"$LOGS/$1.status"
}

for half in 0 1; do
  [ -n "${halves[half]}" ] && run "$half" "${halves[half]}" &
done
wait

ran=0
for half in 0 1; do
  [ -n "${halves[half]}" ] || continue
  log="$LOGS/$half"
  cat "$log"
  status="$(cat "$log.status")"
  [ "$status" -eq 124 ] && fail "timed out after 300s"
  [ "$status" -ne 0 ] && fail "GUT exited with status $status"
  # GUT 9.7.1 exits 0 when a test script doesn't parse, and when no test ran.
  grep -qE 'Parse Error|Failed to load script' "$log" && fail "a script failed to load"
  grep -q 'Nothing was run' "$log" && fail "no tests ran"
  grep -q 'All tests passed' "$log" || fail "no pass summary"
  ran=$((ran + $(sed -nE 's/^Scripts +([0-9]+).*/\1/p' "$log" | head -1)))
done
[ "$ran" -eq "$count" ] || fail "$ran of $count test files ran"
echo "UNIT OK: $count files"
