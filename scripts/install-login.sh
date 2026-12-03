#!/usr/bin/env bash
# DeloWay login: skip the SDDM greeter and log straight into the DeloWay session, where
# the DeloWay lock screen asks for your password before anything is usable (it locks on
# the first shell start of every session while the autologin file below exists). The lock
# screen follows your DeloWay theme (any of the nine) and authenticates through PAM
# (/etc/pam.d/deloway, pam_faillock included).
#
# It also installs the DeloWay SDDM theme with your current theme's colours, so the
# greeter matches if you ever turn autologin off.
#
# Usage: scripts/install-login.sh            enable (asks for sudo)
#        scripts/install-login.sh --remove   back to the SDDM greeter (keeps the theme)
#        scripts/install-login.sh --status   show what is set
#
# Note: KWallet is no longer unlocked by the greeter's password; apps that keep secrets
# there may ask for it once per session.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
CONF=/etc/sddm.conf.d/20-deloway-autologin.conf
SESSION=/usr/share/wayland-sessions/deloway.desktop
USER_NAME="$(id -un)"

case "${1:-}" in
--status)
    if [[ -f "$CONF" ]]; then echo "Autologin: on ($(grep -E '^(User|Session)=' "$CONF" | paste -sd' '))"; else echo "Autologin: off (SDDM greeter)"; fi
    grep -hs '^Current=' /etc/sddm.conf.d/*.conf | sed 's/^/SDDM theme: /' || true
    exit 0 ;;
--remove)
    sudo rm -f "$CONF"
    echo "Autologin removed: the SDDM greeter asks for your password from the next boot."
    exit 0 ;;
"") ;;
*) echo "Unknown option: $1" >&2; exit 2 ;;
esac

[[ "$USER_NAME" != root ]] || { echo "Run this as your own user, not root." >&2; exit 1; }
command -v sddm >/dev/null || { echo "SDDM is not installed." >&2; exit 1; }
[[ -f "$SESSION" ]] || { echo "Missing $SESSION (run install.sh first)." >&2; exit 1; }
[[ -f /etc/pam.d/deloway ]] || { echo "Missing /etc/pam.d/deloway: the lock screen could not check passwords (run install.sh first)." >&2; exit 1; }

"$REPO/scripts/install-sddm-theme.sh"

echo "Enabling autologin for $USER_NAME into the DeloWay session ($CONF)…"
printf '# Written by DeloWay scripts/install-login.sh — remove with: install-login.sh --remove\n[Autologin]\nUser=%s\nSession=%s\nRelogin=false\n' \
    "$USER_NAME" "$(basename "$SESSION")" | sudo tee "$CONF" >/dev/null
sudo chmod 644 "$CONF"

echo "Done. From the next boot DeloWay starts directly and shows its own login (lock) screen."
