#!/usr/bin/env bash
# Send Graeson a phone push through ntfy.sh (decision 0011).
#
#   infra/notify.sh <kind> "<one-line summary>" <github-url>
#
# kind: report | question | blocked | village
# village is news from the staging world (#294): its link is "-", for none.
# Sends ONLY the summary line and the link, never the full report: anyone who
# knows the topic can read it. The topic lives outside the repo, in
# $GODWORLD_NTFY_TOPIC_FILE (default /srv/godworld/ntfy-topic), readable by
# group godworld only.
set -euo pipefail

usage() { echo "usage: $0 report|question|blocked|village \"<summary>\" <github-url> [--dry-run]" >&2; exit 2; }
[ $# -ge 3 ] || usage
kind=$1 summary=$2 url=$3 dry=${4:-}

case "$kind" in
  report)   title="god-world: progress report"; priority=default; tags=memo ;;
  question) title="god-world: question for you"; priority=high;    tags=question ;;
  blocked)  title="god-world: blocked";          priority=high;    tags=warning ;;
  village)  title="god-world: the village";      priority=low;     tags=house ;;
  *) usage ;;
esac
[ ${#summary} -le 200 ] || { echo "summary must be one line, at most 200 characters" >&2; exit 2; }
case "$summary" in *$'\n'*) echo "summary must be one line" >&2; exit 2 ;; esac
case "$kind:$url" in village:-|*:https://github.com/gwbrickner/god-world/*) ;; *) echo "url must be a github.com/gwbrickner/god-world link" >&2; exit 2 ;; esac

topic_file=${GODWORLD_NTFY_TOPIC_FILE:-/srv/godworld/ntfy-topic}
[ -r "$topic_file" ] || { echo "notify: topic file $topic_file missing or unreadable; push NOT sent" >&2; exit 1; }
click=()
[ "$url" = "-" ] || click=(-H "Click: $url")
topic=$(tr -d '[:space:]' < "$topic_file")
[ -n "$topic" ] || { echo "notify: topic file is empty; push NOT sent" >&2; exit 1; }

if [ "$dry" = "--dry-run" ]; then
  echo "would POST to ntfy.sh/<topic>: [$priority] $title | $summary | $url"
  exit 0
fi
curl -fsS --max-time 15 \
  -H "Title: $title" -H "Priority: $priority" -H "Tags: $tags" "${click[@]}" \
  --data-binary "$summary" "https://ntfy.sh/$topic" > /dev/null
echo "notify: sent ($kind)"
