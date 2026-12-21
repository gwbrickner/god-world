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

REPO="$(cd "$(dirname "$0")/.." && pwd)"
SESSION="$USER-auto"
CLAUDE="${GODWORLD_CLAUDE:-$HOME/.local/bin/claude}"
PROMPT="The agent watchdog restarted this session because no Claude session was running. Follow CLAUDE.md: rebuild where things stand from GitHub (Status issue, your in-progress issues and handoff comments, open PRs, question issues), start the mailbox watch and the 15-minute check-in loop, then keep working."

say() { echo "agent-watchdog: $*"; }

# A person closed this agent on purpose: `touch ~/.godworld-agent-stop` keeps it closed.
if [ -e "$HOME/.godworld-agent-stop" ]; then
  say "~/.godworld-agent-stop is there; not starting anything"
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
