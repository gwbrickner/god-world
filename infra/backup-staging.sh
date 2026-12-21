#!/usr/bin/env bash
# Copy the staging world and its memories while they run.
#
#   infra/backup-staging.sh daily|pre-deploy
#
# godworld-staging-backup.timer makes the daily one, and deploy-staging.sh the
# one before each deploy. Each is a folder named after the time (UTC) in
# ~/godworld-staging/backups/<kind>/, with saves/ and memory/ in it. Older ones
# are deleted. infra/restore-staging.sh puts one back.
#
# Uses SQLite's online backup, so nothing has to stop and a copy is never half of
# a write. The world's last autosave is what gets copied, at most a game hour old.
set -euo pipefail

STAGING="$HOME/godworld-staging"
INFRA="$(cd "$(dirname "$0")" && pwd)"

case "${1:-}" in
  daily) keep=7 ;;
  pre-deploy) keep=5 ;;
  *) echo "usage: $0 daily|pre-deploy" >&2; exit 2 ;;
esac
FOLDER="$STAGING/backups/$1"

say() { echo "backup-staging: $*"; }

partial=""
finish() {
  status=$?
  if [ -n "$partial" ] && [ -d "$partial" ]; then rm -r "$partial"; fi
  # Nobody watches the nightly run. A failed deploy sends its own push.
  if [ "$status" != 0 ] && [ "$kind" = daily ]; then
    "$INFRA/notify.sh" blocked "staging backup failed; see journalctl --user -u godworld-staging-backup" \
      "https://github.com/gwbrickner/god-world/blob/main/infra/README.md#backups" || true
  fi
}
kind="$1"
trap finish EXIT

# Copies one database and checks the copy.
copy() {
  python3 - "$1" "$2" <<'PY'
import pathlib
import sqlite3
import sys

source = sqlite3.connect(pathlib.Path(sys.argv[1]).absolute().as_uri() + "?mode=ro", uri=True, timeout=30)
target = sqlite3.connect(sys.argv[2])
source.backup(target)
found = target.execute("PRAGMA integrity_check").fetchone()[0]
target.close()
source.close()
if found != "ok":
    sys.exit(f"backup-staging: the copy of {sys.argv[1]} is damaged: {found}")
PY
}

shopt -s nullglob
saves=("$STAGING"/saves/*.sqlite)
if [ ${#saves[@]} = 0 ]; then
  say "no world to back up yet"
  exit 0
fi

mkdir -p "$FOLDER"
partial="$(mktemp -d "$FOLDER/.partial-XXXXXX")"
mkdir "$partial/saves" "$partial/memory"
# The world first: when it connects, the brain forgets whatever is newer than the
# world (docs/contracts/sim-brain.md, crash safety), but it can't fill a gap.
for save in "${saves[@]}"; do copy "$save" "$partial/saves/$(basename "$save")"; done
memory="$STAGING/memory/memory.sqlite"
if [ -f "$memory" ]; then copy "$memory" "$partial/memory/memory.sqlite"; fi

name="$(date -u +%Y%m%dT%H%M%SZ)"
mv -T "$partial" "$FOLDER/$name"
say "made $FOLDER/$name"

# Only folders this script made. Names sort by time.
find "$FOLDER" -mindepth 1 -maxdepth 1 -type d -name '20[0-9][0-9][0-9][0-9][0-9][0-9]T[0-9][0-9][0-9][0-9][0-9][0-9]Z' \
  | sort | head -n "-$keep" | while read -r old; do
    rm -r "$old"
    say "deleted $old"
  done
