#!/usr/bin/env bash
# Put a backup of the staging world and its memories back, and start it.
#
#   infra/restore-staging.sh <backup folder>
#
# For crashes and bugs only: the world has no rewind (core rule 3). Takes a folder
# made by infra/backup-staging.sh. What was there is kept in
# ~/godworld-staging/backups/before-restore/, never deleted.
set -euo pipefail

STAGING="$HOME/godworld-staging"
WORLD=godworld-staging.service
BRAIN=godworld-brain.service

fail() { echo "restore-staging: $*" >&2; exit 1; }

[ $# = 1 ] || { echo "usage: $0 <backup folder>" >&2; exit 2; }
[ -d "$1" ] || fail "there's no folder $1"
backup="$(cd "$1" && pwd)"
shopt -s nullglob
saves=("$backup"/saves/*.sqlite)
[ ${#saves[@]} = 1 ] || fail "$backup should hold one world in saves/, but has ${#saves[@]}"

# Everything that can go wrong with the copy happens before anything stops.
new="$(mktemp -d "$STAGING/.restore-XXXXXX")"
trap 'if [ -d "$new" ]; then rm -r "$new"; fi' EXIT
mkdir "$new/saves" "$new/memory"
cp "${saves[0]}" "$new/saves/"
if [ -f "$backup/memory/memory.sqlite" ]; then cp "$backup/memory/memory.sqlite" "$new/memory/"; fi
python3 - "$new"/saves/*.sqlite "$new"/memory/*.sqlite <<'PY' || fail "$backup is damaged; nothing was changed"
import sqlite3
import sys

for path in sys.argv[1:]:
    if sqlite3.connect(path).execute("PRAGMA integrity_check").fetchone()[0] != "ok":
        sys.exit(f"{path} is damaged")
PY

# The world first: it saves as it stops, and the brain can still hear from it.
systemctl --user stop "$WORLD"
systemctl --user stop "$BRAIN"
old="$STAGING/backups/before-restore/$(date -u +%Y%m%dT%H%M%SZ)"
mkdir -p "$(dirname "$old")"
mkdir "$old"
for folder in saves memory; do
  if [ -d "$STAGING/$folder" ]; then mv "$STAGING/$folder" "$old/$folder"; fi
  mv "$new/$folder" "$STAGING/$folder"
done
systemctl --user start "$BRAIN"
systemctl --user start "$WORLD"
echo "restore-staging: restored $backup; what was there is in $old"

# A world that can't start exits within a second or two.
sleep "${GODWORLD_DEPLOY_WAIT:-5}"
systemctl --user is-active --quiet "$WORLD" || fail "$WORLD isn't running; see journalctl --user -u godworld-staging"
systemctl --user is-active --quiet "$BRAIN" || fail "$BRAIN isn't running; see journalctl --user -u godworld-brain"
