#!/usr/bin/env bash
# Starts the DeloWay shell (Quickshell). Hyprland's autostart and restart-shell.sh use it.
# Under VMware the guest GL driver leaves Quickshell's surfaces black, so there (and only
# there: deloway-session sets DELOWAY_SOFTWARE_GL from systemd-detect-virt) Mesa renders
# the shell in software. The compositor itself keeps the GPU.
DIR="${DELOWAY_DIR:-$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)}"
[ "${DELOWAY_SOFTWARE_GL:-0}" = 1 ] && export LIBGL_ALWAYS_SOFTWARE=1
exec quickshell -p "$DIR/shell"
