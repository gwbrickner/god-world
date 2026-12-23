#!/usr/bin/env bash
# The launcher (infra/windows/play.cmd and play.ps1) against a stand-in for the GitHub
# release, in the PowerShell 5.1 that comes with Windows. Runs in Git Bash on the CI
# runner; test_windows.sh calls it.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TMP="$(mktemp -d)"
win() { cygpath -w "$1"; }
SERVER_PID=""
PANEL_PID=""
cleanup() {
  [ -n "$SERVER_PID" ] && kill "$SERVER_PID" 2>/dev/null
  [ -n "$PANEL_PID" ] && kill "$PANEL_PID" 2>/dev/null
  rm -rf "$TMP"
}
trap cleanup EXIT
fail() { echo "PLAY FAIL: $*" >&2; cat "$TMP"/*.log >&2; exit 1; }

RELEASE="$TMP/release"
GAME="$TMP/a folder/god-world" # a space, as in many user names
COPIES="$TMP/a folder/god-world-backups"
LIVE="$TMP/live"
mkdir -p "$RELEASE" "$TMP/a folder"
"$ROOT/.venv/Scripts/python.exe" -u -m http.server 0 --bind 127.0.0.1 --directory "$(win "$RELEASE")" >"$TMP/server.log" 2>&1 &
SERVER_PID=$!
port=""
for _ in $(seq 50); do
  port="$(sed -n 's/.* port \([0-9]*\) .*/\1/p' "$TMP/server.log")"
  [ -n "$port" ] && break
  sleep 0.2
done
[ -n "$port" ] || fail "the stand-in for GitHub never started"

# play <release URL> <more options>...
play() {
  local url="$1"
  shift
  powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$(win "$ROOT/infra/windows/play.ps1")" \
    -ReleaseUrl "$url" -Folder "$(win "$GAME")" -Backups "$(win "$COPIES")" -NoStart "$@" >"$TMP/play.log" 2>&1 </dev/null
}
publish() { # <version> <what the exe says>
  mkdir -p "$TMP/files"
  echo "$2" >"$TMP/files/god-world.exe"
  "$ROOT/.venv/Scripts/python.exe" -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1], "w").write(sys.argv[2], "god-world.exe")' \
    "$(win "$RELEASE/god-world-windows.zip")" "$(win "$TMP/files/god-world.exe")" || fail "can't make a zip"
  echo "$1" >"$RELEASE/version.txt"
}
said() { grep -qF -- "$1" "$TMP/play.log" || fail "it never said: $1"; }
has() { grep -q "^$1" "$GAME/build/god-world.exe" || fail "the client here isn't the $1 one"; }
UP="http://127.0.0.1:$port"
DOWN="http://127.0.0.1:1"

LC_ALL=C grep -n '[^ -~	]' "$ROOT/infra/windows/play.ps1" && fail "play.ps1 has more than plain ASCII"

play "$UP" -Address some-host && fail "it worked without a release"
said "no published build yet"
play "$DOWN" -Address some-host && fail "it worked without a network"
said "Is this PC online?"

publish one first
play "$UP" -Address "http://nope" && fail "it took a bad address"
said "isn't an address"
play "$UP" -Address some-host:8770 || fail "the first run failed"
has first
play "$UP" || fail "the second run failed"
said "You have the newest version."
said "-- --connect some-host:8770"

rm "$RELEASE/god-world-windows.zip" # so that a download would fail
play "$UP" -Address other-host || fail "it needed the zip again"
said "You have the newest version."
said "-- --connect other-host"

publish two second
play "$UP" || fail "the update failed"
said "Updated."
has second
said "-- --connect other-host"

echo three >"$RELEASE/version.txt"
echo "not a zip" >"$RELEASE/god-world-windows.zip"
play "$UP" || fail "a broken download stopped it"
said "can't be unpacked"
said "Starting the version you have."
has second
play "$DOWN" || fail "no network stopped it, with a client here"
said "Starting the version you have."

publish four fourth
exec 9<"$GAME/build/god-world.exe" # as if the game is open
play "$UP" || fail "a client in use stopped it"
exec 9<&-
[ -s "$GAME/build/god-world.exe" ] || fail "the client is gone"

# The real world's backups, from the real panel server.
back_up() { # <name>
  mkdir -p "$LIVE/backups/daily/$1/saves" "$LIVE/backups/daily/$1/memory"
  echo "the world" >"$LIVE/backups/daily/$1/saves/world.sqlite"
}
copies() { (cd "$COPIES" && ls | tr '\n' ' '); }
[ ! -e "$COPIES" ] || fail "it made a folder for backups without any"
back_up 20270101T050700Z
"$ROOT/.venv/Scripts/python.exe" -u "$(win "$ROOT/infra/panel-server.py")" --port 0 --bind 127.0.0.1 --live "$(win "$LIVE")" \
  >"$TMP/panel.log" 2>&1 &
PANEL_PID=$!
panel=""
for _ in $(seq 50); do
  panel="$(sed -n 's/^panel: .*:\([0-9]*\)\/.*/\1/p' "$TMP/panel.log")"
  [ -n "$panel" ] && break
  sleep 0.2
done
[ -n "$panel" ] || fail "the panel server never started"
copy() { play "$UP" -Address 127.0.0.1:8770 -PanelPort "$panel" "$@"; }
copy || fail "it failed with a backup"
said "Copying the world's newest backup"
[ "$(copies)" = "20270101T050700Z.zip " ] || fail "the copies are: $(copies)"
"$ROOT/.venv/Scripts/python.exe" -c 'import sys, zipfile; assert zipfile.ZipFile(sys.argv[1]).namelist() == ["saves/world.sqlite"]' \
  "$(win "$COPIES/20270101T050700Z.zip")" || fail "the copy hasn't got the world"
copy || fail "it failed with the backup already here"
grep -q "Copying" "$TMP/play.log" && fail "it copied the same one twice"
echo "his own" >"$COPIES/notes.txt"
back_up 20270102T050700Z
copy || fail "it failed with a second backup"
back_up 20270103T050700Z
copy -MostBackups 2 || fail "it failed with a third backup"
[ "$(copies)" = "20270102T050700Z.zip 20270103T050700Z.zip notes.txt " ] || fail "the copies are: $(copies)"
back_up 20270104T050700Z
copy -MostBytes 1 || fail "it failed with too little room"
[ "$(copies)" = "20270104T050700Z.zip notes.txt " ] || fail "the newest one should stay: $(copies)"
play "$UP" -Address other-host || fail "a world without backups stopped it"

# Through play.cmd, as a double click does.
cmd.exe //c "$(win "$ROOT/infra/windows/play.cmd")" -ReleaseUrl "$UP" -Folder "$(win "$GAME")" -Backups "$(win "$COPIES")" -NoStart \
  >"$TMP/play.log" 2>&1 </dev/null || fail "play.cmd failed"
has fourth
said "-- --connect other-host"
echo "PLAY OK"
