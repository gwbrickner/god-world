#!/usr/bin/env bash
# How long a tick of the world takes with more and more villagers (#389), as a Markdown table. Throwaway worlds with
# the same seed, no model. Times are CPU time of the thread (where /proc has it), so a busy core doesn't
# stretch them. Minutes of work on one core.
#
#   infra/scale_bench.sh [villagers...]      # 30 100 300 500 without any
#
# TICKS (300) is how many are measured, and CORE (7) is where it runs: leave the model's cores alone.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
godot="${GODOT:-godot}"
[ $# -gt 0 ] || set -- 30 100 300 500
work="$(mktemp -d)"
trap 'rm -r "$work"' EXIT
pin=(nice -n 19)
if command -v taskset >/dev/null; then pin=(taskset -c "${CORE:-7}" nice -n 19); fi
echo "| Villagers | ms a tick | slowest | the most by system | a save |"
echo "| --- | --- | --- | --- | --- |"
for people in "$@"; do
  mkdir "$work/$people"
  XDG_DATA_HOME="$work" "${pin[@]}" "$godot" --headless --path "$root/sim" -s "$root/tests/sim/scale_bench.gd" -- \
    "$people" "${TICKS:-300}" "$work/$people" 2>&1 | grep -E '^\||ERROR' || { echo "no result with $people" >&2; exit 1; }
done
