#!/usr/bin/env bash
# Run the real command lines: --run-ticks (good and bad input), --server, and
# saving and resuming across restarts, SIGTERM and a hard kill.
set -uo pipefail

GODOT="${GODOT:-godot}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TMP="$(mktemp -d)"
SERVER_PID=""
LAUNCHER_PID=""
cleanup() {
  [ -n "$SERVER_PID" ] && kill "$SERVER_PID" 2>/dev/null
  [ -n "$LAUNCHER_PID" ] && kill "$LAUNCHER_PID" 2>/dev/null && wait "$LAUNCHER_PID"
  rm -rf "$TMP"
}
trap cleanup EXIT

fail() { echo "MODES FAIL: $*" >&2; cat "$TMP"/*.log >&2; exit 1; }
sim() { timeout 60 "$GODOT" --headless --path "$ROOT/sim" -- "$@"; }

"$GODOT" --headless --path "$ROOT/sim" -- --server --client-port 0 --brain-url none --save-dir "$TMP/server" >"$TMP/server.log" 2>&1 &
SERVER_PID=$!

sim --run-ticks 1500 >"$TMP/run.log" 2>&1 || fail "--run-ticks 1500 didn't exit 0"
grep -q 'finished at tick 1500 ' "$TMP/run.log" || fail "--run-ticks 1500 didn't stop at tick 1500"
sim --run-ticks nope >"$TMP/bad.log" 2>&1 && fail "--run-ticks accepted a non-number"
sim --run-ticks >"$TMP/missing.log" 2>&1 && fail "--run-ticks accepted a missing number"

wait_for() {
  for _ in $(seq 50); do
    grep -q "$1" "$2" && return
    sleep 0.2
  done
  fail "never saw '$1'"
}

wait_for 'server: started at tick 0 ' "$TMP/server.log"
sleep 2
kill -0 "$SERVER_PID" 2>/dev/null || fail "server stopped on its own"
grep -hE '(^|[^A-Z_])(ERROR|SCRIPT ERROR|USER ERROR):' "$TMP/server.log" "$TMP/run.log" && fail "errors in log"

# A hard kill loses nothing that was saved: the world is the same one.
kill -9 "$SERVER_PID"
wait "$SERVER_PID" 2>/dev/null
SERVER_PID=""
SAVES="$TMP/server"
first="$(ls "$SAVES")"
sim --run-ticks 130 --save-dir "$SAVES" >"$TMP/first.log" 2>&1 || fail "couldn't resume after a kill"
sim --run-ticks 20 --save-dir "$SAVES" >"$TMP/second.log" 2>&1 || fail "couldn't resume after run-ticks"
sim --server --client-port 0 --brain-url nope --save-dir "$TMP/nobrain" >"$TMP/badbrain.log" 2>&1 && fail "--brain-url accepted a bad address"
# The live world never idles (#438). It saves and stops at once, because the stop file is already there.
touch "$TMP/stop"
sim --server --never-idle --client-port 0 --brain-url none --save-dir "$TMP/awake" --stop-file "$TMP/stop" \
  >"$TMP/awake.log" 2>&1 || fail "--never-idle didn't start"
grep -q 'server: never idle' "$TMP/awake.log" || fail "--never-idle was ignored"
grep -q 'server: never idle' "$TMP/server.log" && fail "a server without --never-idle never idles"
# A quicker fast speed is only for a throwaway world (#295).
sim --server --client-port 0 --brain-url none --save-dir "$SAVES" --fast-tick-seconds 0.01 >"$TMP/quick.log" 2>&1 \
  && fail "--fast-tick-seconds ran a world that isn't a throwaway one"
grep -q 'only for a save folder with a .throwaway file' "$TMP/quick.log" || fail "--fast-tick-seconds didn't say why not"
grep -q 'finished at tick 150 ' "$TMP/second.log" || fail "run-ticks didn't resume from the save"

# SIGTERM through the launcher saves and exits 0, and the next start resumes.
GODOT="$GODOT" "$ROOT/infra/run-server.sh" --client-port 0 --brain-url none --save-dir "$SAVES" >"$TMP/launcher.log" 2>&1 &
LAUNCHER_PID=$!
wait_for 'server: started at tick 150 ' "$TMP/launcher.log"
kill -TERM "$LAUNCHER_PID"
wait "$LAUNCHER_PID" || fail "launcher didn't exit 0 on SIGTERM"
LAUNCHER_PID=""
grep -q 'server: stopped at tick 150 ' "$TMP/launcher.log" || fail "no clean stop on SIGTERM"
[ "$(ls "$SAVES")" = "$first" ] || fail "a restart changed the save files"

# A save that can't be read, or a choice of two, stops the run and is left alone.
mkdir "$TMP/bad"
echo "not a database, but long enough to look like one" >"$TMP/bad/x.sqlite"
cp "$TMP/bad/x.sqlite" "$TMP/original"
sim --run-ticks 1 --save-dir "$TMP/bad" >"$TMP/corrupt.log" 2>&1 && fail "ran over a corrupt save"
cmp -s "$TMP/bad/x.sqlite" "$TMP/original" || fail "a corrupt save was changed"
cp "$SAVES/$first" "$SAVES/copy.sqlite"
sim --run-ticks 1 --save-dir "$SAVES" >"$TMP/two.log" 2>&1 && fail "picked between two saves"
sim --run-ticks 1 --save-dir >"$TMP/nodir.log" 2>&1 && fail "--save-dir accepted a missing path"
echo "MODES OK"
