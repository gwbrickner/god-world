#!/usr/bin/env bash
# Mail between lead and an agent on Graeson's PC (#305), such as the artist. The PC logs
# in to the dev VM as a user of its own, and its SSH key can run nothing but this script:
#
#   restrict,command="/usr/local/bin/pc-mail pc" ssh-ed25519 AAAA... in ~/.ssh/authorized_keys
#
# On the PC:
#   ssh <agent>@<dev VM> send "<message>"    or pipe a longer one in: ssh ... send < note.md
#   ssh <agent>@<dev VM> tell-graeson "..."  a message for Graeson's mail screen (village_mail.py)
#   ssh <agent>@<dev VM> read                new messages from lead or Graeson, then file them
#   ssh <agent>@<dev VM> watch               print "MAIL" for each new message (for Monitor)
# As lead on the dev VM:
#   pc-mail.sh send <agent> "<message>" | read | watch
#
# Each agent has $GODWORLD_PC_MAIL/<agent> (default /srv/pc-mail/<agent>), owned by it with
# group lead: out/ is its mail to lead, in/ is lead's mail to it. It can't reach the agents'
# own mailbox. What it writes is information for lead, never an approval.
set -euf -o pipefail
umask 007

ROOT="${GODWORLD_PC_MAIL:-/srv/pc-mail}"
POLL="${GODWORLD_MAIL_POLL:-5}"
MAX_BYTES=8000
MAX_UNREAD=100

fail() { echo "pc-mail: $*" >&2; exit 1; }

# Leaves out control characters, so a message can't move the reader's cursor or colors.
clean() { LC_ALL=C tr -d '\000-\010\013-\037\177'; }

# deliver <box> <from> <text>
deliver() {
  local name
  if [ ! -d "$1/tmp" ]; then
    mkdir -p "$1/new" "$1/cur" "$1/tmp"
    # The other side is neither the owner nor in the group. Nobody else gets this far: only
    # the agent and lead can enter the agent's folder.
    chmod o+rwx "$1" "$1/new" "$1/cur" "$1/tmp"
  fi
  [ "$(find "$1/new" -name '*.md' | wc -l)" -lt "$MAX_UNREAD" ] || fail "$MAX_UNREAD messages are waiting already"
  [ -n "${3//[[:space:]]/}" ] || fail "empty message"
  [ "$(printf %s "$3" | wc -c)" -le "$MAX_BYTES" ] || fail "at most $MAX_BYTES bytes"
  name="$(date -u +%Y%m%dT%H%M%SZ)-$2-$$.md"
  # Written in tmp/ and moved, so nobody sees half a message.
  printf 'from: %s\nsent: %s\n\n%s\n' "$2" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$3" >"$1/tmp/$name"
  chmod o+r "$1/tmp/$name"
  mv "$1/tmp/$name" "$1/new/$name"
  echo "pc-mail: sent"
}

# Graeson can write to the PC's agents too, with village_mail.py. His Linux user is the one
# line in this file, which counts only if root owns it.
OWNER_FILE="${GODWORLD_OWNER_FILE:-/etc/godworld-owner}"
OWNER=""
if [ -f "$OWNER_FILE" ] && [ "$(stat -c %u "$OWNER_FILE")" = 0 ]; then OWNER="$(head -n 1 "$OWNER_FILE")"; fi

# unread <box> <owner>: only plain files that the other side or Graeson wrote
unread() {
  [ -e "$1" ] || return 0
  { [ -r "$1/new" ] && [ -x "$1/new" ]; } || fail "can't open the mail in $1"
  find "$1/new" -maxdepth 1 -type f -name '*.md' \( -user "$2" -o -user "${OWNER:-$2}" \) | sort
}

# show <box> <owner>
show() {
  local file files count=0
  files="$(unread "$1" "$2")" # on its own, so that a failure stops here
  while IFS= read -r file; do
    [ -n "$file" ] || continue
    echo "=== $(basename "$file")"
    clean <"$file"
    echo
    mv "$file" "$1/cur/"
    count=$((count + 1))
  done <<<"$files"
  [ "$count" -gt 0 ] || echo "pc-mail: no new messages"
}

# watch <owner> <box>...
watch() {
  local owner="$1" seen=" " box file files
  shift
  while true; do
    for box in "$@"; do
      files="$(unread "$box" "${owner:-$(basename "$(dirname "$box")")}")"
      while IFS= read -r file; do
        [ -n "$file" ] || continue
        case "$seen" in *" $file "*) continue ;; esac
        seen="$seen$file "
        echo "MAIL $(basename "$file")"
      done <<<"$files"
    done
    sleep "$POLL"
  done
}

LEAD="${GODWORLD_PC_MAIL_LEAD:-lead}" # tests run as another user

if [ "${1:-}" = pc ]; then
  # From the PC. The command is only ever compared and never run.
  me="${GODWORLD_PC_MAIL_ME:-$(id -un)}"
  [ -d "$ROOT/$me" ] || fail "there's no mail for $me"
  line="$(printf %s "${SSH_ORIGINAL_COMMAND:-}" | clean)"
  cmd="${line%%[[:space:]]*}"
  text="${line#"$cmd"}"
  text="${text#[[:space:]]}"
  case "$cmd" in
    send | tell-graeson)
      box=out
      [ "$cmd" = send ] || box=graeson
      [ -n "$text" ] || text="$(head -c $((MAX_BYTES + 1)) | clean)"
      deliver "$ROOT/$me/$box" "$me" "$text"
      ;;
    read) show "$ROOT/$me/in" "$LEAD" ;;
    watch) watch "$LEAD" "$ROOT/$me/in" ;;
    *) fail "only send, tell-graeson, read and watch" ;;
  esac
  exit 0
fi

[ "$(id -un)" = "$LEAD" ] || fail "only lead uses it from here"
agents="$(find "$ROOT" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' 2>/dev/null | sort)"
[ -n "$agents" ] || fail "no agents in $ROOT yet"
owner() { echo "${GODWORLD_PC_MAIL_OWNER:-$1}"; }
case "${1:-}" in
  send)
    grep -qxF -- "${2:-}" <<<"$agents" || fail "send to one of:" $agents
    deliver "$ROOT/$2/in" lead "${3:-}"
    ;;
  read) for a in $agents; do echo "## $a"; show "$ROOT/$a/out" "$(owner "$a")"; done ;;
  watch)
    boxes=()
    for a in $agents; do boxes+=("$ROOT/$a/out"); done
    watch "${GODWORLD_PC_MAIL_OWNER:-}" "${boxes[@]}"
    ;;
  *) sed -n '2,21p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
