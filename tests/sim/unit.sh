#!/usr/bin/env bash
# Run the GUT tests in tests/sim/ headless, in as many runs side by side as there are cores
# to use, from 2 to 4. UNIT_RUNS sets another number, UNIT_SECONDS how long one may take.
# UNIT_PART=1/2 runs only every second file, 2/2 the others: ci does both at once.
set -uo pipefail

GODOT="${GODOT:-godot}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TEST_DIR="${1:-$ROOT/tests/sim}"
LOGS="$(mktemp -d)"
trap 'rm -rf "$LOGS"' EXIT
CORES="$(nproc)"
RUNS="${UNIT_RUNS:-$((CORES < 2 ? 2 : CORES > 4 ? 4 : CORES))}"
SECONDS_EACH="${UNIT_SECONDS:-600}"
PART="${UNIT_PART:-1/1}"

fail() { echo "UNIT FAIL: $*" >&2; exit 1; }

[[ "$PART" =~ ^([1-9])/([1-9])$ ]] && [ "${BASH_REMATCH[1]}" -le "${BASH_REMATCH[2]}" ] || fail "UNIT_PART is like 1/2, not $PART"
NUMBER="${BASH_REMATCH[1]}" PARTS="${BASH_REMATCH[2]}"

# GUT finds its own classes through the project's class cache, which a fresh
# checkout doesn't have until the project is imported once.
# Godot 4.7.2 aborts at the end of the first import after a GDExtension is added
# to a project that was imported without it. The next import is clean, so try
# twice.
import() { timeout 120 "$GODOT" --headless --path "$ROOT/sim" --import >"$LOGS/import" 2>&1; }
import || import || { cat "$LOGS/import"; fail "import failed twice"; }

# The files go around, so that each run gets about the same.
parts=()
for ((i = 0; i < RUNS; i++)); do parts+=(""); done
count=0
seen=0
for file in "$TEST_DIR"/test_*.gd; do
  [ -e "$file" ] || fail "no tests in $TEST_DIR"
  seen=$((seen + 1))
  [ $((seen % PARTS)) -eq $((NUMBER % PARTS)) ] || continue
  parts[count % RUNS]+="${parts[count % RUNS]:+,}$file"
  count=$((count + 1))
done

# Each run has its own user:// folder, since some files use the same names in it.
run() { # <number> <files, with commas between them>
  XDG_DATA_HOME="$LOGS/data$1" timeout "$SECONDS_EACH" "$GODOT" --headless --path "$ROOT/sim" -s res://addons/gut/gut_cmdln.gd \
    -gpre_run_script="$ROOT/tests/sim/same_luck.gd" -gtest="$2" -gexit -gdisable_colors >"$LOGS/$1" 2>&1
  echo $? >"$LOGS/$1.status"
}

for ((i = 0; i < RUNS; i++)); do
  [ -n "${parts[i]}" ] && run "$i" "${parts[i]}" &
done
wait

ran=0
for ((i = 0; i < RUNS; i++)); do
  [ -n "${parts[i]}" ] || continue
  log="$LOGS/$i"
  cat "$log"
  status="$(cat "$log.status")"
  [ "$status" -eq 124 ] && fail "timed out after ${SECONDS_EACH}s"
  [ "$status" -ne 0 ] && fail "GUT exited with status $status"
  # GUT 9.7.1 exits 0 when a test script doesn't parse, and when no test ran.
  grep -qE 'Parse Error|Failed to load script' "$log" && fail "a script failed to load"
  grep -q 'Nothing was run' "$log" && fail "no tests ran"
  grep -q 'All tests passed' "$log" || fail "no pass summary"
  ran=$((ran + $(sed -nE 's/^Scripts +([0-9]+).*/\1/p' "$log" | head -1)))
done
[ "$ran" -eq "$count" ] || fail "$ran of $count test files ran"
echo "UNIT OK: $count of $seen files"
