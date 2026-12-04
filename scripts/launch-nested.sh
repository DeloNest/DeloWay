#!/usr/bin/env bash
# ==============================================================================
# DeloWay — nested development session
#
# Runs Hyprland in a window on the current desktop with this repo's shell, isolated
# from the real session:
#   * HOME points at a throw-away sandbox, so ~/.config/deloway, GTK settings,
#     fontconfig and the shell's state files are written there, not to your home;
#   * GSETTINGS_BACKEND=memory, so gsettings writes (theme, fonts, icons) never
#     reach your dconf database;
#   * a private D-Bus session bus (dbus-run-session), so the nested shell's notification
#     server, tray and portal clients, and the theme engine's environment updates never
#     touch the real session's bus; the theme engine only signals kitty/Nautilus/Thunar
#     processes whose HOME is the sandbox;
#   * only the shell is autostarted: no second polkit agent, LocalSend or wallpaper
#     daemon competing with the real session.
#
# Usage: scripts/launch-nested.sh [--fresh] [--size WxH]
#   --fresh      empty the sandbox first (first run: Setup Wizard, default config)
#   --size WxH   nested output size (default 1600x1000)
#
# Env: DELOWAY_NESTED_HOME  sandbox directory (default $XDG_RUNTIME_DIR/deloway-nested)
#
# Closing the window (or Ctrl+Alt+Delete → Log out inside it) ends the session. The nested
# compositor's instance signature is written to $DELOWAY_NESTED_HOME/instance, so
#   HYPRLAND_INSTANCE_SIGNATURE=$(cat …/instance) hyprctl …
# and  WAYLAND_DISPLAY=$(cat …/wayland-display) grim shot.png  reach the nested session.
# ==============================================================================
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)"
SANDBOX="${DELOWAY_NESTED_HOME:-${XDG_RUNTIME_DIR:-/tmp}/deloway-nested}"
SIZE="1600x1000"
FRESH=false

while [ $# -gt 0 ]; do
    case "$1" in
        --fresh) FRESH=true ;;
        --size) SIZE="${2:?--size needs WxH}"; shift ;;
        -h|--help) sed -n '2,28p' "$0"; exit 0 ;;
        *) echo "Unknown option: $1" >&2; exit 1 ;;
    esac
    shift
done

if [ -z "${WAYLAND_DISPLAY:-}" ] && [ -z "${DISPLAY:-}" ]; then
    echo "Error: no graphical session (Wayland/X11) to nest into." >&2
    exit 1
fi

# Never let --fresh empty anything but a sandbox this script created.
if [ "$FRESH" = true ] && [ -d "$SANDBOX" ]; then
    if [ ! -f "$SANDBOX/.deloway-nested" ]; then
        echo "Refusing to empty $SANDBOX: not a DeloWay nested sandbox." >&2
        exit 1
    fi
    rm -rf -- "$SANDBOX"
fi
mkdir -p "$SANDBOX/.config/deloway" "$SANDBOX/Desktop"
[ -f "$SANDBOX/.config/deloway/hypr-theme.conf" ] || cp "$PROJECT_DIR/config/hypr-theme.conf" "$SANDBOX/.config/deloway/hypr-theme.conf" 2>/dev/null || true
touch "$SANDBOX/.deloway-nested"

# Nested config: the real hyprland.conf with the repo path pinned (HOME changes below),
# a fixed output size and only the shell autostarted.
CONF="$SANDBOX/hyprland-nested.conf"
{
    sed -E \
        -e "s|^\\\$delowayDir = .*|\$delowayDir = $PROJECT_DIR|" \
        -e 's|^monitor = .*|monitor = , '"$SIZE"', auto, 1|' \
        -e '/^exec-once/d' \
        "$PROJECT_DIR/config/hyprland.conf"
    echo ""
    echo "# nested session: shell only, and tell the caller how to reach this instance"
    echo "exec-once = quickshell -p \$delowayDir/shell"
    # printenv, not $VAR: Hyprland expands $VARs in its config at parse time, before it
    # sets WAYLAND_DISPLAY to its own socket.
    echo "exec-once = sh -c 'printenv HYPRLAND_INSTANCE_SIGNATURE > \"$SANDBOX/instance\"; printenv WAYLAND_DISPLAY > \"$SANDBOX/wayland-display\"'"
} > "$CONF"
rm -f "$SANDBOX/instance" "$SANDBOX/wayland-display"

echo "=========================================================="
echo " DeloWay nested session"
echo "   repo:    $PROJECT_DIR"
echo "   sandbox: $SANDBOX"
echo "   output:  $SIZE"
echo "=========================================================="

export HOME="$SANDBOX"
unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME
export GSETTINGS_BACKEND=memory
export DELOWAY_DIR="$PROJECT_DIR"
export DELOWAY_CONFIG="$SANDBOX/.config/deloway/deloway.json"
export AQ_NO_MODIFIERS=1

# Hyprland 0.57+ reads Lua only: the same conversion deloway-session does at login.
# DELOWAY_NESTED_HYPRLAND runs another Hyprland binary (e.g. a newer one unpacked aside).
HYPR_BIN="${DELOWAY_NESTED_HYPRLAND:-Hyprland}"
HYPR_VER=$("$HYPR_BIN" --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+' | head -1)
if [ -n "$HYPR_VER" ] && [ "$(printf '%s\n0.57\n' "$HYPR_VER" | sort -V | head -1)" = "0.57" ]; then
    export DELOWAY_HYPR_LUA=1
    python3 "$PROJECT_DIR/scripts/deloway_hypr.py" conf2lua "$CONF" "${CONF%.conf}.lua" || exit 1
    CONF="${CONF%.conf}.lua"
else
    export DELOWAY_HYPR_LUA=0
fi

command -v dbus-run-session >/dev/null 2>&1 || { echo "Error: dbus-run-session (dbus) is required." >&2; exit 1; }
if [ -n "${DELOWAY_NESTED_HYPRLAND:-}" ]; then
    exec dbus-run-session -- "$HYPR_BIN" -c "$CONF"
elif command -v start-hyprland >/dev/null 2>&1; then
    exec dbus-run-session -- start-hyprland -- -c "$CONF"
else
    exec dbus-run-session -- Hyprland -c "$CONF"
fi
