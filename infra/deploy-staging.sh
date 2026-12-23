#!/usr/bin/env bash
# Update the staging world to the latest `stable` and restart it. That's the version Graeson
# plays: a commit of main that lead has chosen (set-stable.sh, decision 0065).
#
#   infra/deploy-staging.sh [--dry-run]
#
# Works on its own checkout, ~/godworld-staging/repo, never on the working copy
# it's run from. Saves live next to it in ~/godworld-staging/saves.
# --dry-run runs every check and prints what would happen, changing nothing.
set -euo pipefail

UNIT=godworld-staging.service
BRAIN=godworld-brain.service # the world dials it; started first
PANEL=godworld-panel.service
STAGING="$HOME/godworld-staging"
REPO="$STAGING/repo"
BRANCH="${GODWORLD_STAGING_BRANCH:-stable}"
UNIT_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"

fail() { echo "deploy-staging: $*" >&2; exit 1; }
run() {
  if [ "$dry" = 1 ]; then echo "would run: $*"; else "$@"; fi
}

dry=0
case "${1:-}" in
  "") ;;
  --dry-run) dry=1 ;;
  *) echo "usage: $0 [--dry-run]" >&2; exit 2 ;;
esac

if [ -d "$REPO/.git" ]; then
  [ -z "$(git -C "$REPO" status --porcelain)" ] || fail "$REPO has local changes; not deploying"
  [ "$(git -C "$REPO" branch --show-current)" = "$BRANCH" ] || fail "$REPO isn't on $BRANCH; not deploying"
  run git -C "$REPO" fetch --quiet origin "$BRANCH"
  # Fast-forward only: stops if the checkout has commits that the branch doesn't.
  git -C "$REPO" merge-base --is-ancestor HEAD "origin/$BRANCH" || fail "$REPO has commits that $BRANCH doesn't; not deploying"
  # The new version may change the save format, which older ones can't read. Made
  # before the checkout moves, so that a deploy without a backup is tried again.
  run "$(dirname "$0")/backup-staging.sh" pre-deploy
  run git -C "$REPO" merge --quiet --ff-only "origin/$BRANCH"
else
  source_url="$(git -C "$(dirname "$0")" remote get-url origin)"
  run mkdir -p "$STAGING"
  run git clone --quiet --branch "$BRANCH" "$source_url" "$REPO"
fi

run mkdir -p "$STAGING/saves" "$STAGING/memory" "$STAGING/thoughts" "$UNIT_DIR"
# The brain first, so the world finds it when it starts. An older checkout may not
# have the brain's or the panel's unit yet.
units=()
for unit in "$BRAIN" "$UNIT" "$PANEL"; do
  if [ -f "$REPO/infra/systemd/$unit" ] || [ "$dry" = 1 ]; then units+=("$unit"); fi
done
for unit in "${units[@]}"; do run cp "$REPO/infra/systemd/$unit" "$UNIT_DIR/$unit"; done
run systemctl --user daemon-reload
for unit in "${units[@]}"; do
  run systemctl --user enable --quiet "$unit"
  # Stopping the world saves it, and the new version resumes that save.
  run systemctl --user restart "$unit"
done
[ "$dry" = 1 ] && exit 0

# A world that can't start (a bad save, say) exits within a second or two.
sleep "${GODWORLD_DEPLOY_WAIT:-5}"
systemctl --user is-active --quiet "$UNIT" || fail "$UNIT isn't running; see journalctl --user -u godworld-staging"
if [ -f "$UNIT_DIR/$BRAIN" ]; then
  systemctl --user is-active --quiet "$BRAIN" || fail "$BRAIN isn't running; see journalctl --user -u godworld-brain"
fi
if [ -f "$UNIT_DIR/$PANEL" ]; then
  systemctl --user is-active --quiet "$PANEL" || fail "$PANEL isn't running; see journalctl --user -u godworld-panel"
fi
echo "deploy-staging: running $(git -C "$REPO" log -1 --format='%h %s')"
