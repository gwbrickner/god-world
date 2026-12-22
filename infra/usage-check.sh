#!/usr/bin/env bash
# Is this account's weekly Claude usage at or over the limit Graeson set (95%, or another
# one for this account)?
# Reads what usage-snapshot.sh saved. Prints the percentage, then exits
#   0  under the limit
#   3  at or over it: stop work (handoff, stop lock, no restarts)
#   4  unknown: no snapshot, no rate_limits in it, older than 30 minutes, or
#      the week has reset since it said over
set -euo pipefail
file="${GODWORLD_USAGE_FILE:-$HOME/.godworld-usage.json}"
# Graeson can set another limit for one account: a number in this file (decision 0055).
limit_file="${GODWORLD_USAGE_LIMIT_FILE:-$HOME/.godworld-usage-limit}"
limit="${GODWORLD_USAGE_LIMIT:-$(cat "$limit_file" 2>/dev/null || echo 95)}"
max_age="${GODWORLD_USAGE_MAX_AGE:-1800}"
python3 - "$file" "$limit" "$max_age" <<'PY'
import json, os, sys, time
path, limit, max_age = sys.argv[1], float(sys.argv[2]), float(sys.argv[3])
try:
    age = time.time() - os.path.getmtime(path)
    week = (json.load(open(path)).get("rate_limits") or {}).get("seven_day") or {}
except (OSError, ValueError):
    print("usage: unknown (no snapshot)")
    sys.exit(4)
pct = week.get("used_percentage")
if not isinstance(pct, (int, float)):
    print("usage: unknown (no weekly figure)")
    sys.exit(4)
resets = week.get("resets_at")
if pct >= limit and not (isinstance(resets, (int, float)) and resets <= time.time()):
    # Over the limit stays true until the week resets, however old the snapshot:
    # a stopped agent can't refresh it.
    print(f"usage: {pct:.0f}% of the week, at or over the limit ({limit:.0f}%)")
    sys.exit(3)
if age > max_age or pct >= limit:
    print(f"usage: unknown (snapshot {age / 60:.0f} min old, or the week has reset since)")
    sys.exit(4)
print(f"usage: {pct:.0f}% of the week (limit {limit:.0f}%)")
sys.exit(0)
PY
