#!/usr/bin/env bash
# Run the real command lines: --run-ticks (good and bad input) and --server.
set -uo pipefail

GODOT="${GODOT:-godot}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TMP="$(mktemp -d)"
SERVER_PID=""
cleanup() {
  [ -n "$SERVER_PID" ] && kill "$SERVER_PID" 2>/dev/null
  rm -rf "$TMP"
}
trap cleanup EXIT

fail() { echo "MODES FAIL: $*" >&2; cat "$TMP"/*.log >&2; exit 1; }
sim() { timeout 60 "$GODOT" --headless --path "$ROOT/sim" -- "$@"; }

"$GODOT" --headless --path "$ROOT/sim" -- --server >"$TMP/server.log" 2>&1 &
SERVER_PID=$!

sim --run-ticks 1500 >"$TMP/run.log" 2>&1 || fail "--run-ticks 1500 didn't exit 0"
grep -q 'finished at tick 1500 ' "$TMP/run.log" || fail "--run-ticks 1500 didn't stop at tick 1500"
sim --run-ticks nope >"$TMP/bad.log" 2>&1 && fail "--run-ticks accepted a non-number"
sim --run-ticks >"$TMP/missing.log" 2>&1 && fail "--run-ticks accepted a missing number"

for _ in $(seq 50); do
  grep -q 'server: started' "$TMP/server.log" && break
  sleep 0.2
done
grep -q 'server: started at tick 0 ' "$TMP/server.log" || fail "server didn't start"
sleep 2
kill -0 "$SERVER_PID" 2>/dev/null || fail "server stopped on its own"
grep -hE '(^|[^A-Z_])(ERROR|SCRIPT ERROR|USER ERROR):' "$TMP/server.log" "$TMP/run.log" && fail "errors in log"
echo "MODES OK"
