#!/usr/bin/env bash
# Copies the real world's backups to this machine, and shows that the newest one still opens (#386).
#
#   infra/pull-live-backups.sh [--test]
#
# Runs on the dev server, every night, by godworld-live-copy.timer. It only reads on the live server.
# A copy that was deleted there stays here: the monthly ones are kept for good. With --test, or on
# Mondays, the newest world is loaded from its copy into a throwaway folder and runs for a game hour.
set -euo pipefail

FROM="${GODWORLD_LIVE_HOST:-godworld-live}:godworld-live/backups/"
TO="${GODWORLD_LIVE_COPIES:-$HOME/godworld-live-copies}"
KEY="${GODWORLD_LIVE_KEY:-$HOME/.ssh/id_ed25519_godworld_live}"
INFRA="$(cd "$(dirname "$0")" && pwd)"
GODOT="${GODOT:-$HOME/.local/bin/godot}"
KEEP=60 # nightly copies of `daily`; the live server deletes its own sooner

say() { echo "pull-live-backups: $*"; }
work=""
finish() {
  status=$?
  if [ -n "$work" ] && [ -d "$work" ]; then rm -r "$work"; fi
  if [ "$status" != 0 ]; then
    "$INFRA/notify.sh" blocked "the copy of the live world's backups failed or doesn't open" \
      "https://github.com/gwbrickner/god-world/blob/main/infra/README.md#the-real-world" || true
  fi
}
trap finish EXIT

mkdir -p "$TO"
for kind in daily weekly monthly pre-update; do
  mkdir -p "$TO/$kind"
  "${GODWORLD_RSYNC:-rsync}" -a --ignore-existing -e "ssh -i $KEY -o IdentitiesOnly=yes -o BatchMode=yes" "$FROM$kind/" "$TO/$kind/" \
    || { say "can't copy $kind" >&2; exit 1; }
done
newest="$(find "$TO/daily" -mindepth 1 -maxdepth 1 -type d -name '20*Z' | sort | tail -1)"
[ -n "$newest" ] || { say "there's no daily backup to copy" >&2; exit 1; }
say "have $(find "$TO" -mindepth 2 -maxdepth 2 -type d -name '20*Z' | wc -l) copies, the newest is $(basename "$newest")"

find "$TO/daily" -mindepth 1 -maxdepth 1 -type d -name '20*Z' | sort | head -n "-$KEEP" | while read -r old; do rm -r "$old"; done

if [ "${1:-}" = --test ] || [ "$(date +%u)" = 1 ]; then
  work="$(mktemp -d)"
  cp -r "$newest/saves" "$work/saves"
  timeout 300 "$GODOT" --headless --path "$INFRA/../sim" -- --run-ticks 60 --save-dir "$work/saves" >"$work/log" 2>&1 \
    || { tail -20 "$work/log" >&2; say "the newest backup doesn't open" >&2; exit 1; }
  if grep -q "SCRIPT ERROR" "$work/log"; then tail -20 "$work/log" >&2; exit 1; fi
  say "the world from $(basename "$newest") opens and runs"
fi
