#!/usr/bin/env bash
# The real sim dials the real brain service, a second sim is turned away, and
# the sim goes on when the brain stops. No model is involved.
set -uo pipefail

GODOT="${GODOT:-godot}"
UV="${UV:-uv}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TMP="$(mktemp -d)"
PIDS=()
cleanup() {
  [ ${#PIDS[@]} -gt 0 ] && kill "${PIDS[@]}" 2>/dev/null
  rm -rf "$TMP"
}
trap cleanup EXIT

fail() { echo "BRAIN FAIL: $*" >&2; cat "$TMP"/*.log >&2; exit 1; }

wait_for() { # <text> <log>
  for _ in $(seq 75); do
    grep -q "$1" "$TMP/$2.log" 2>/dev/null && return
    sleep 0.2
  done
  fail "never saw '$1' in the $2 log"
}

sim() { # <name>
  "$GODOT" --headless --path "$ROOT/sim" -- --server --client-port 0 --brain-url "ws://localhost:$port/v1/sim" \
    --save-dir "$TMP/$1" >"$TMP/$1.log" 2>&1 &
  PIDS+=($!)
}

"$UV" sync --frozen --quiet --project "$ROOT" || fail "can't install the brain's packages"
(cd "$ROOT/brain" && exec "$ROOT/.venv/bin/python" -m godworld_brain --port 0 --memory-db "$TMP/memory.sqlite" \
  --thought-log "$TMP/thoughts.jsonl") >"$TMP/brain.log" 2>&1 &
brain=$!
PIDS+=("$brain")
wait_for "Uvicorn running on" brain
port="$(sed -n 's/.*Uvicorn running on http:\/\/127.0.0.1:\([0-9]*\).*/\1/p' "$TMP/brain.log")"

sim first
wait_for "^brain: connected to" first
grep -q "sim connected: world" "$TMP/brain.log" || fail "the brain didn't take the hello"
sim second
wait_for "^brain: not connected.*another sim is already connected" second

kill "$brain"
wait_for "^brain: not connected" first
for sim_pid in "${PIDS[@]:1}"; do
  kill -0 "$sim_pid" 2>/dev/null || fail "a sim stopped along with the brain"
done
grep -hE '(^|[^A-Z_])(ERROR|SCRIPT ERROR|USER ERROR):' "$TMP"/*.log && fail "errors in the log"
echo "BRAIN OK"
