#!/usr/bin/env bash
# Automated Windows test (decision 0023): run on a windows-latest CI runner in
# Git Bash. Nobody has to try the client by hand.
#
#   GODOT=<Godot win64 console exe> EXE=<exported god-world.exe> tests/windows/test_windows.sh
#
# 1. The exported client starts (--smoke-test).
# 2. A world runs from source on Windows and serves the contract's test client,
#    every message is checked against the schemas, and a clean stop saves
#    through godot-sqlite's Windows DLL.
# 3. With CLIENT_SELF_TEST=1 (once #21 lands), the exported client connects to
#    that world and checks what it gets.
# 4. The launcher gets, updates and starts the client (test_play.sh).
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
UV="${UV:-uv}"
: "${GODOT:?set GODOT to the Godot win64 console exe}"
: "${EXE:?set EXE to the exported god-world.exe}"
TMP="$(mktemp -d)"
# Windows programs want Windows paths (D:/a/...), not /d/a/...
win() { cygpath -m "$1"; }
SERVER_PID=""
cleanup() { [ -n "$SERVER_PID" ] && kill "$SERVER_PID" 2>/dev/null; rm -rf "$TMP"; }
trap cleanup EXIT
fail() { echo "WINDOWS FAIL: $*" >&2; for f in "$TMP"/*.log; do echo "--- $f" >&2; cat "$f" >&2; done; exit 1; }
errors_in() { grep -hE '(^|[^A-Z_])(ERROR|SCRIPT ERROR|USER ERROR):' "$@"; }

# 1. The exported client starts.
timeout 60 "$EXE" --headless --log-file "$(win "$TMP/smoke.log")" -- --smoke-test || fail "exported exe --smoke-test failed"
grep -q '^smoke-test: main scene ready' "$TMP/smoke.log" || fail "exported exe never printed the smoke-test marker"

# 2. A world from source, a test client, a clean stop that saves.
# A fresh checkout has no class cache until it's imported once. The first import
# after adding a GDExtension can abort at exit (tests/sim/unit.sh), so allow two.
imp() { timeout 300 "$GODOT" --headless --path "$(win "$ROOT/sim")" --log-file "$(win "$TMP/import.log")" --import; }
imp || imp || fail "the project doesn't import"
"$GODOT" --headless --path "$(win "$ROOT/sim")" --log-file "$(win "$TMP/server.log")" -- \
  --server --client-port 0 --save-dir "$(win "$TMP/saves")" --stop-file "$(win "$TMP/stop")" &
SERVER_PID=$!
port=""
for _ in $(seq 100); do
  port="$(sed -n 's/^server: clients can connect on port \([0-9]*\).*/\1/p' "$TMP/server.log" 2>/dev/null | tr -d '\r')"
  [ -n "$port" ] && break
  sleep 0.3
done
[ -n "$port" ] || fail "server never said which port it's on"

timeout 90 "$GODOT" --headless --path "$(win "$ROOT/sim")" --log-file "$(win "$TMP/client.log")" \
  -s "$(win "$ROOT/tests/sim/client_probe.gd")" -- "$port" || fail "test client failed"
tr -d '\r' <"$TMP/client.log" | (cd "$ROOT" && "$UV" run --frozen python tests/sim/check_client_messages.py --no-brain) \
  || fail "messages break the contract"

# 3. The exported client against the same world, once it can self-test (#21).
if [ "${CLIENT_SELF_TEST:-0}" = 1 ]; then
  timeout 90 "$EXE" --headless --log-file "$(win "$TMP/self-test.log")" -- --self-test "ws://127.0.0.1:$port/v1/client" \
    || fail "exported client self-test failed"
  grep -qE '^self-test: [1-9][0-9]* of [0-9]+ places have a model' "$TMP/self-test.log" \
    || fail "the exported client has no models"
  grep -qE '^self-test: [1-9][0-9]* of [0-9]+ villagers are people' "$TMP/self-test.log" \
    || fail "the exported client has no kit for people"
else
  echo "windows: the client has no --self-test yet (#21); skipped"
fi

touch "$TMP/stop"
for _ in $(seq 100); do kill -0 "$SERVER_PID" 2>/dev/null || break; sleep 0.3; done
kill -0 "$SERVER_PID" 2>/dev/null && fail "server didn't stop after the stop file"
wait "$SERVER_PID"; status=$?; SERVER_PID=""
[ "$status" -eq 0 ] || fail "server exited with $status"
grep -q '^server: stopped at tick' "$TMP/server.log" || fail "server didn't report a clean stop"
ls "$TMP/saves"/*.sqlite >/dev/null 2>&1 || fail "no save written (godot-sqlite on Windows)"
errors_in "$TMP/server.log" "$TMP/smoke.log" && fail "errors in the logs"
"$ROOT/tests/windows/test_play.sh" || fail "the launcher failed"
echo "WINDOWS OK"
