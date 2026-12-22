#!/usr/bin/env bash
# Starts this agent's Claude session again if it isn't running (decision 0013:
# lead and builder keep working on their own). A session that only hit a usage
# limit is still running, and its own check-in loop picks up again when the
# limit resets, so this only acts when there's no `claude` process at all.
#
#   infra/agent-watchdog.sh [--dry-run]
#
# Run it from a systemd user timer (infra/systemd/godworld-agent-watchdog.*).
# The new session runs detached in tmux: `tmux attach -t <user>-auto`.
set -euo pipefail
USER="${USER:-$(id -un)}" # cron leaves it unset

REPO="$(cd "$(dirname "$0")/.." && pwd)"
SESSION="$USER-auto"
CLAUDE="${GODWORLD_CLAUDE:-$HOME/.local/bin/claude}"
PROMPT="The agent watchdog restarted this session because no Claude session was running. Follow CLAUDE.md: rebuild where things stand from GitHub (Status issue, your in-progress issues and handoff comments, open PRs, question issues), start the mailbox watch and the 15-minute check-in loop, then keep working."

say() { echo "agent-watchdog: $*"; }

# Graeson closed this agent on purpose: a lock keeps it closed. Lead sets
# another agent's lock in the shared folder when Graeson asks to shut it off
# (`touch /srv/godworld/stop/builder`); removing it lets the watchdog bring
# the agent back. ~/.godworld-agent-stop works too, for the agent's own user.
LOCKS="${GODWORLD_STOP_DIR:-/srv/godworld/stop}"
for lock in "$LOCKS/$USER" "$HOME/.godworld-agent-stop"; do
  if [ -e "$lock" ]; then
    say "$lock is there; not starting anything"
    exit 0
  fi
done

# Graeson's rule: no work once this account has used 95% of its week. Unknown
# (no snapshot yet) doesn't block, so a first start still works.
usage_status=0
usage="$("$REPO/infra/usage-check.sh")" || usage_status=$?
if [ "$usage_status" = 3 ]; then
  say "not starting anything: $usage"
  exit 0
fi
if pgrep -u "$USER" -x claude >/dev/null; then
  say "a session is running; nothing to do"
  exit 0
fi
if tmux has-session -t "$SESSION" 2>/dev/null; then
  say "tmux session $SESSION exists but has no claude; leaving it for a person to look at"
  exit 0
fi
if [ "${1:-}" = --dry-run ]; then
  say "would start: tmux new-session -d -s $SESSION in $REPO"
  exit 0
fi
tmux new-session -d -s "$SESSION" -c "$REPO" "$CLAUDE" --continue --permission-mode auto "$PROMPT"
say "started a session in tmux ($SESSION)"
