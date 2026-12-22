#!/usr/bin/env bash
# Lead and builder talk through a mailbox on godworld-dev, so a question or a
# direction reaches the other agent in seconds instead of at its next check-in.
#
#   infra/agent-msg.sh send <lead|builder|graeson> "<message>"   leave a message (he reads it in village_mail.py)
#   infra/agent-msg.sh send everyone "<message>"         lead only: to the builder and to every agent on the PC (pc-mail.sh)
#   infra/agent-msg.sh read                              print new messages to you, then file them
#   infra/agent-msg.sh list                              show new messages without filing them
#   infra/agent-msg.sh watch                             print "MAIL <file>" for each new message (for Claude Code's Monitor tool)
#
# Mailbox: $GODWORLD_MAILBOX (default /srv/godworld/mailbox), group godworld.
# Each agent has <name>/new (unread) and <name>/cur (read). Only files owned by
# the lead, builder or Graeson's Linux users count. Decisions still get written down on
# GitHub or in docs/decisions/: the mailbox is for talking, not for the record.
set -euo pipefail

MAILBOX="${GODWORLD_MAILBOX:-/srv/godworld/mailbox}"
AGENTS="lead builder"
ME="${GODWORLD_AGENT:-$(id -un)}"
POLL="${GODWORLD_MAIL_POLL:-5}"

fail() { echo "agent-msg: $*" >&2; exit 1; }
is_agent() { case " $AGENTS " in *" $1 "*) return 0 ;; esac; return 1; }
# Only files the agents' own users wrote count. Tests run as another user, so
# they can name who else may write (GODWORLD_MAIL_OWNERS); nothing else does.
# Graeson writes with village_mail.py: his Linux user is the one line in OWNER_FILE,
# which counts only if root owns it.
OWNER_FILE="${GODWORLD_OWNER_FILE:-/etc/godworld-owner}"
OWNERS="${GODWORLD_MAIL_OWNERS:-$AGENTS}"
if [ -f "$OWNER_FILE" ] && [ "$(stat -c %u "$OWNER_FILE")" = 0 ]; then OWNERS="$OWNERS $(head -n 1 "$OWNER_FILE")"; fi
owner_ok() { case " $OWNERS " in *" $(stat -c %U "$1") "*) return 0 ;; esac; return 1; }
setup() {
  for a in $AGENTS; do mkdir -p "$MAILBOX/$a/new" "$MAILBOX/$a/cur" "$MAILBOX/$a/tmp"; done
  chmod -R g+rwX "$MAILBOX" 2>/dev/null || true
}

cmd="${1:-}"; shift || true
is_agent "$ME" || fail "you're '$ME', not one of: $AGENTS (set GODWORLD_AGENT to test)"
[ -d "$MAILBOX" ] || setup

case "$cmd" in
  send)
    to="${1:-}"; text="${2:-}"
    if [ "$to" = everyone ]; then
      [ "$ME" = lead ] || fail "only lead writes to everyone"
      [ -n "$text" ] || fail "empty message"
      failed=""
      "$0" send builder "$text" || failed=" builder"
      # The agents on the PC, if there are any. One that fails doesn't stop the others.
      for box in "${GODWORLD_PC_MAIL:-/srv/pc-mail}"/*/; do
        [ -d "$box" ] || continue
        name="$(basename "$box")"
        "$(dirname "$0")/pc-mail.sh" send "$name" "$text" >/dev/null && echo "pc-mail: sent to $name" || failed="$failed $name"
      done
      [ -z "$failed" ] || fail "didn't reach:$failed"
      exit 0
    fi
    is_agent "$to" || [ "$to" = graeson ] || fail "send to one of: $AGENTS graeson"
    [ "$to" != "$ME" ] || fail "that's you"
    [ -n "$text" ] || fail "empty message"
    setup
    mkdir -p "$MAILBOX/$to/new" "$MAILBOX/$to/cur" "$MAILBOX/$to/tmp"
    name="$(date -u +%Y%m%dT%H%M%SZ)-$ME-$$.md"
    # Write in tmp/ and move into new/, so a watcher never sees half a message.
    printf 'from: %s\nto: %s\nsent: %s\n\n%s\n' "$ME" "$to" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$text" >"$MAILBOX/$to/tmp/$name"
    mv "$MAILBOX/$to/tmp/$name" "$MAILBOX/$to/new/$name"
    echo "agent-msg: sent to $to ($name)"
    ;;
  list|read)
    shopt -s nullglob
    files=("$MAILBOX/$ME/new"/*.md)
    [ ${#files[@]} -gt 0 ] || { echo "agent-msg: no new messages"; exit 0; }
    for f in "${files[@]}"; do
      if ! owner_ok "$f"; then echo "agent-msg: ignoring $f (not from lead or builder)" >&2; continue; fi
      echo "=== $(basename "$f")"; cat "$f"; echo
      if [ "$cmd" = read ]; then mv "$f" "$MAILBOX/$ME/cur/"; fi
    done
    ;;
  watch)
    seen=" "
    while true; do
      for f in "$MAILBOX/$ME/new"/*.md; do
        [ -e "$f" ] || continue
        case "$seen" in *" $f "*) continue ;; esac
        seen="$seen$f "
        owner_ok "$f" && echo "MAIL $f"
      done
      sleep "$POLL"
    done
    ;;
  *) sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
