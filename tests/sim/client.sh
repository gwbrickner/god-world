#!/usr/bin/env bash
# Start the real server, connect a client to it, and check every message the
# client gets against the contract's schemas.
set -uo pipefail

GODOT="${GODOT:-godot}"
UV="${UV:-uv}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TMP="$(mktemp -d)"
SERVER_PID=""
cleanup() {
  [ -n "$SERVER_PID" ] && kill "$SERVER_PID" 2>/dev/null
  rm -rf "$TMP"
}
trap cleanup EXIT

fail() { echo "CLIENT FAIL: $*" >&2; cat "$TMP"/*.log >&2; exit 1; }

"$GODOT" --headless --path "$ROOT/sim" -- --server --client-port 0 --brain-url none --save-dir "$TMP/saves" >"$TMP/server.log" 2>&1 &
SERVER_PID=$!
for _ in $(seq 50); do
  port="$(sed -n 's/^server: clients can connect on port //p' "$TMP/server.log")"
  [ -n "$port" ] && break
  sleep 0.2
done
[ -n "$port" ] || fail "server never said which port it's on"

timeout 60 "$GODOT" --headless --path "$ROOT/sim" -s "$ROOT/tests/sim/client_probe.gd" -- "$port" >"$TMP/client.log" 2>&1 \
  || fail "client failed"
(cd "$ROOT" && "$UV" run --frozen python tests/sim/check_client_messages.py) <"$TMP/client.log" || fail "messages break the contract"

# The real client app draws that server's world.
timeout 60 "$GODOT" --headless --path "$ROOT/sim" -- --self-test "ws://127.0.0.1:$port/v1/client" >"$TMP/app.log" 2>&1 \
  || fail "client self-test failed"
grep -q '^self-test: the client works' "$TMP/app.log" || fail "client self-test didn't say it worked"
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
