#!/usr/bin/env bash
# Deploy `stable` to the staging world if it has moved since the last deploy (decision 0065).
#
#   infra/auto-deploy-staging.sh [--dry-run]
#
# godworld-staging-deploy.timer runs this from the staging checkout. A failed
# deploy sends one phone push per commit, however often the timer retries it.
# --dry-run prints what would happen and changes nothing.
set -euo pipefail

STAGING="$HOME/godworld-staging"
REPO="$STAGING/repo"
BRANCH="${GODWORLD_STAGING_BRANCH:-stable}"
INFRA="$(cd "$(dirname "$0")" && pwd)"
FAILED="$STAGING/deploy-failed"     # the commit whose deploy failed last
NOTIFIED="$STAGING/deploy-notified" # the commit the last push was about
# No terminal to ask on: a missing login has to fail, not wait forever.
export GIT_TERMINAL_PROMPT=0

say() { echo "auto-deploy-staging: $*"; }
holds() { [ -f "$1" ] && [ "$(cat "$1")" = "$2" ]; }

notify_once() {
  holds "$NOTIFIED" "$1" && return 0
  # A push that couldn't be sent is tried again on the next run.
  if "$INFRA/notify.sh" blocked "staging deploy failed: ${1:0:7}" "https://github.com/gwbrickner/god-world/commit/$1"; then
    echo "$1" > "$NOTIFIED"
  fi
}

dry=0
case "${1:-}" in
  "") ;;
  --dry-run) dry=1 ;;
  *) echo "usage: $0 [--dry-run]" >&2; exit 2 ;;
esac

[ -d "$REPO/.git" ] || { say "no staging checkout; run infra/deploy-staging.sh once first" >&2; exit 1; }
newest="$(git -C "$REPO" ls-remote --exit-code origin "refs/heads/$BRANCH" | cut -f1)" \
  || { say "can't reach origin; trying again next time" >&2; exit 1; }

# Is it already in the checkout? A commit it doesn't have yet is an error
# here, which also means the branch has moved.
if git -C "$REPO" merge-base --is-ancestor "$newest" HEAD 2>/dev/null; then
  if [ "$dry" = 0 ] && holds "$FAILED" "$newest"; then notify_once "$newest"; fi
  say "nothing to do, $BRANCH is still at ${newest:0:7}"
  exit 0
fi

# A restart drops every connected client, so only restart for changes the
# world runs on. The panel only needs its own restart. Docs, tests and CI just
# move the checkout forward.
WORLD_PATHS='^(sim/|content/|schemas/|brain/|infra/run-server\.sh$|infra/deploy-staging\.sh$|infra/systemd/)'
PANEL_PATHS='^(panel/|infra/panel-server\.py$)'
if git -C "$REPO" fetch --quiet origin "$BRANCH" 2>/dev/null \
  && ! git -C "$REPO" diff --name-only HEAD FETCH_HEAD | grep -Eq "$WORLD_PATHS"; then
  panel=0
  if git -C "$REPO" diff --name-only HEAD FETCH_HEAD | grep -Eq "$PANEL_PATHS"; then panel=1; fi
  if [ "$dry" = 1 ]; then
    say "$BRANCH moved to ${newest:0:7} without touching the world; would move the checkout, no restart"
    if [ "$panel" = 1 ]; then say "would restart only the panel"; fi
    exit 0
  fi
  if git -C "$REPO" merge --quiet --ff-only FETCH_HEAD 2>/dev/null; then
    if [ "$panel" = 1 ] && ! systemctl --user restart godworld-panel.service; then
      echo "$newest" > "$FAILED"
      notify_once "$newest"
      exit 1
    fi
    rm -f "$FAILED" "$NOTIFIED"
    if [ "$panel" = 1 ]; then
      say "$BRANCH moved to ${newest:0:7}; restarted only the panel"
      exit 0
    fi
    say "$BRANCH moved to ${newest:0:7} without touching the world; checkout moved, no restart"
    exit 0
  fi
  # Couldn't move it (local changes, another branch): the full deploy says why.
fi

if [ "$dry" = 1 ]; then
  say "$BRANCH moved to ${newest:0:7}; would deploy it:"
  exec "$INFRA/deploy-staging.sh" --dry-run
fi
if "$INFRA/deploy-staging.sh"; then
  rm -f "$FAILED" "$NOTIFIED"
else
  echo "$newest" > "$FAILED"
  notify_once "$newest"
  exit 1
fi
