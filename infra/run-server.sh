#!/usr/bin/env bash
# Run the headless world so that SIGTERM and SIGINT save it before it exits.
#
#   infra/run-server.sh [--save-dir PATH] [--client-port N]
#
# Godot 4.7 dies on SIGTERM without telling any script. This traps the signal
# and creates the file that the sim's --stop-file option watches for.
#
# Under systemd, set KillMode=mixed. The default also signals Godot directly,
# which kills it before it can save.
set -uo pipefail

GODOT="${GODOT:-godot}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RUN_DIR="$(mktemp -d)"
STOP_FILE="$RUN_DIR/stop"
trap 'rm -f "$STOP_FILE"; rmdir "$RUN_DIR"' EXIT
trap 'touch "$STOP_FILE"' TERM INT

# Background jobs of a script ignore SIGINT, so Ctrl+C only reaches this script.
"$GODOT" --headless --path "$ROOT/sim" -- --server --stop-file "$STOP_FILE" "$@" &
pid=$!

# A trapped signal interrupts `wait`, so keep waiting until Godot is gone. The
# last `wait` returns its exit status.
while kill -0 "$pid" 2>/dev/null; do wait "$pid"; done
wait "$pid"
