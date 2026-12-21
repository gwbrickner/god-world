#!/usr/bin/env bash
# Claude Code status line command: keeps the latest status line input (with
# rate_limits) in ~/.godworld-usage.json, so usage-check.sh and the watchdog can
# read the weekly usage. Prints a short status line.
# Set it in ~/.claude/settings.json:
#   "statusLine": {"type": "command", "command": "~/god-world/infra/usage-snapshot.sh", "refreshInterval": 60}
set -euo pipefail
input="$(cat)"
file="${GODWORLD_USAGE_FILE:-$HOME/.godworld-usage.json}"
printf '%s' "$input" > "$file.tmp" && mv "$file.tmp" "$file"
printf '%s' "$input" | python3 -c '
import json, sys
week = (json.load(sys.stdin).get("rate_limits") or {}).get("seven_day") or {}
pct = week.get("used_percentage")
print(f"week {pct:.0f}%" if isinstance(pct, (int, float)) else "week ?")
'
