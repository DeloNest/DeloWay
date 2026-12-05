#!/usr/bin/env bash
# restart-shell.sh — safely and cleanly restart DeloWay quickshell
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(dirname "$SCRIPT_DIR")"

# 1. Kill all running quickshell instances
killall -9 quickshell 2>/dev/null || true

# 2. Wait until processes are completely terminated
for i in {1..20}; do
    if ! pgrep -x quickshell >/dev/null 2>&1; then
        break
    fi
    sleep 0.1
done
sleep 0.5

# 3. Spawn quickshell cleanly
if command -v hyprctl >/dev/null 2>&1; then
    python3 "$REPO_DIR/scripts/deloway_hypr.py" dispatch exec "$REPO_DIR/scripts/start-shell.sh"
else
    nohup "$REPO_DIR/scripts/start-shell.sh" >/dev/null 2>&1 &
fi
