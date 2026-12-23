#!/usr/bin/env bash
# Start the real server, connect a client to it, and check every message the
# client gets, and every message a pretend brain gets, against the contracts' schemas.
set -uo pipefail

GODOT="${GODOT:-godot}"
UV="${UV:-uv}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TMP="$(mktemp -d)"
SERVER_PID=""
BRAIN_PID=""
cleanup() {
  [ -n "$SERVER_PID" ] && kill "$SERVER_PID" 2>/dev/null
  [ -n "$BRAIN_PID" ] && kill "$BRAIN_PID" 2>/dev/null
  rm -rf "$TMP"
}
trap cleanup EXIT

fail() { echo "CLIENT FAIL: $*" >&2; cat "$TMP"/*.log >&2; exit 1; }

# The app has its models only in a project that was imported once. Twice: see unit.sh.
import() { timeout 300 "$GODOT" --headless --path "$ROOT/sim" --import >"$TMP/import" 2>&1; }
import || import || { cat "$TMP/import" >&2; fail "the project doesn't import"; }
"$UV" sync --frozen --quiet --project "$ROOT" || fail "can't install the Python packages"
"$ROOT/.venv/bin/python" "$ROOT/tests/sim/fake_brain.py" >"$TMP/brain.log" 2>&1 &
BRAIN_PID=$!
for _ in $(seq 50); do
  brain_port="$(sed -n 's/^port //p' "$TMP/brain.log")"
  [ -n "$brain_port" ] && break
  sleep 0.2
done
[ -n "$brain_port" ] || fail "the pretend brain never started"

"$GODOT" --headless --path "$ROOT/sim" -- --server --client-port 0 --brain-url "ws://127.0.0.1:$brain_port/v1/sim" --save-dir "$TMP/saves" >"$TMP/server.log" 2>&1 &
SERVER_PID=$!
for _ in $(seq 50); do
  port="$(sed -n 's/^server: clients can connect on port //p' "$TMP/server.log")"
  [ -n "$port" ] && break
  sleep 0.2
done
[ -n "$port" ] || fail "server never said which port it's on"
for _ in $(seq 50); do
  grep -q '^brain: connected' "$TMP/server.log" && break
  sleep 0.2
done

timeout 60 "$GODOT" --headless --path "$ROOT/sim" -s "$ROOT/tests/sim/client_probe.gd" -- "$port" >"$TMP/client.log" 2>&1 \
  || fail "client failed"
(cd "$ROOT" && "$UV" run --frozen python tests/sim/check_client_messages.py) <"$TMP/client.log" || fail "messages break the contract"
grep -q '^FAIL' "$TMP/brain.log" && fail "messages to the brain break the contract"
for expected in '"type": "mind_request"' '"type": "god_command"' '"confirmed": false' '"type": "memory_event"'; do
  grep -q "$expected" "$TMP/brain.log" || fail "the brain never got $expected"
done

grep -q '"so_far": *"The well"' "$TMP/client.log" || fail "the client never saw a villager's words while they were written"

# The real client app draws that server's world.
timeout 60 "$GODOT" --headless --path "$ROOT/sim" -- --self-test "ws://127.0.0.1:$port/v1/client" >"$TMP/app.log" 2>&1 \
  || fail "client self-test failed"
grep -q '^self-test: the client works' "$TMP/app.log" || fail "client self-test didn't say it worked"
grep -qE '^self-test: [1-9][0-9]* of [0-9]+ places have a model' "$TMP/app.log" || fail "the client found no models"
grep -qE '^self-test: [1-9][0-9]* of [0-9]+ villagers are people' "$TMP/app.log" || fail "the client found no kit for people"
for bad in "" "not an address"; do
  timeout 60 "$GODOT" --headless --path "$ROOT/sim" -- --self-test "$bad" >"$TMP/bad.log" 2>&1
  [ $? -eq 1 ] || fail "client self-test accepted the address '$bad'"
done

# A second server can't take the same port.
timeout 60 "$GODOT" --headless --path "$ROOT/sim" -- --server --client-port "$port" --brain-url none --save-dir "$TMP/other" >"$TMP/second.log" 2>&1 \
  && fail "two servers on one port"
kill -0 "$SERVER_PID" 2>/dev/null || fail "server stopped on its own"
grep -hE '(^|[^A-Z_])(ERROR|SCRIPT ERROR|USER ERROR):' "$TMP/server.log" "$TMP/app.log" && fail "errors in the log"
echo "CLIENT OK"
