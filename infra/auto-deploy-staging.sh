#!/usr/bin/env bash
# Deploy main to the staging world if it has moved since the last deploy.
#
#   infra/auto-deploy-staging.sh [--dry-run]
#
# godworld-staging-deploy.timer runs this from the staging checkout. A failed
# deploy sends one phone push per commit, however often the timer retries it.
# --dry-run prints what would happen and changes nothing.
set -euo pipefail

STAGING="$HOME/godworld-staging"
REPO="$STAGING/repo"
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
main="$(git -C "$REPO" ls-remote --exit-code origin refs/heads/main | cut -f1)" \
  || { say "can't reach origin; trying again next time" >&2; exit 1; }

# Is main already in the checkout? A commit it doesn't have yet is an error
# here, which also means main has moved.
if git -C "$REPO" merge-base --is-ancestor "$main" HEAD 2>/dev/null; then
  if [ "$dry" = 0 ] && holds "$FAILED" "$main"; then notify_once "$main"; fi
  say "nothing to do, main is still at ${main:0:7}"
  exit 0
fi

if [ "$dry" = 1 ]; then
  say "main moved to ${main:0:7}; would deploy it:"
  exec "$INFRA/deploy-staging.sh" --dry-run
fi
if "$INFRA/deploy-staging.sh"; then
  rm -f "$FAILED" "$NOTIFIED"
else
  echo "$main" > "$FAILED"
  notify_once "$main"
  exit 1
fi
