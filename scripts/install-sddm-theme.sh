#!/usr/bin/env bash
# Install the DeloWay SDDM login theme (system/sddm/deloway) with your current DeloWay
# settings: dark/light, UI language, clock format, font and wallpaper. The greeter runs as
# the sddm user and cannot read ~/.config/deloway, so they are baked into theme.conf.
#
# Usage: scripts/install-sddm-theme.sh            install (asks for sudo), re-run after changing settings
#        scripts/install-sddm-theme.sh --preview  open the theme in a window, nothing installed
#        scripts/install-sddm-theme.sh --remove   back to SDDM's default theme
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$REPO/system/sddm/deloway"
DEST=/usr/share/sddm/themes/deloway
CONF=/etc/sddm.conf.d/10-deloway-theme.conf
CFG="${XDG_CONFIG_HOME:-$HOME/.config}/deloway/deloway.json"

if [[ "${1:-}" == "--remove" ]]; then
    sudo rm -rf "$DEST" "$CONF"
    echo "DeloWay SDDM theme removed; SDDM uses its default theme from the next login."
    exit 0
fi

command -v sddm >/dev/null || { echo "SDDM is not installed." >&2; exit 1; }

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
cp "$SRC/metadata.desktop" "$SRC/Main.qml" "$stage/"

# Settings → theme.conf, wallpaper → background.<ext>. Prints the keyboard layouts last.
layouts="$(python3 - "$CFG" "$stage" "$REPO" <<'EOF'
import json, os, shutil, sys
cfg_path, stage, repo = sys.argv[1:4]
try:
    cfg = json.load(open(cfg_path, encoding="utf-8"))
except (OSError, ValueError):
    cfg = {}
theme, system, top = cfg.get("theme", {}), cfg.get("system", {}), cfg.get("topBar", {})
wall = str(theme.get("wallpaper") or "").removeprefix("file://")
if not os.path.isfile(wall):
    wall = os.path.join(repo, "assets/wallpapers/01-noir-gradient.jpeg")
ext = os.path.splitext(wall)[1].lower() or ".jpg"
shutil.copyfile(wall, os.path.join(stage, "background" + ext))
with open(os.path.join(stage, "theme.conf"), "w", encoding="utf-8") as f:
    f.write("[General]\n")
    f.write(f"background=background{ext}\n")
    # The active DeloWay theme's own colours (Dark, Glass, Light or a colour theme).
    sys.path.insert(0, os.path.join(repo, "scripts"))
    import deloway_themes
    tid = deloway_themes.resolve_id(str(theme.get("themeName") or deloway_themes.default_theme()), True)
    t = deloway_themes.load(tid)
    f.write(f"mode={'dark' if t['isDark'] else 'light'}\n")
    f.write(f"themeId={tid}\n")
    f.write(f"background={t['shell']['surface']}\n".replace("background=", "backgroundColor=", 1))
    f.write(f"ink={t['shell']['ink']}\ntext={t['shell']['text']}\n")
    f.write(f"text2={t['text']['secondary']}\ntext3={t['text']['tertiary']}\n")
    if t.get("accent"):
        f.write(f"focus={t['accent']['color']}\n")
    f.write(f"language={'ar' if system.get('uiLanguage', 'ar') == 'ar' else 'en'}\n")
    f.write(f"font={theme.get('fontFamily') or 'Cairo'}\n")
    f.write(f"clock24={'true' if top.get('clockFormat') == '24h' else 'false'}\n")
print(",".join(system.get("keyboardLayouts") or ["us", "ara"]))
EOF
)"

if [[ "${1:-}" == "--preview" ]]; then
    echo "Preview (test mode: no keyboard layouts or power buttons, nobody is logged in)."
    sddm-greeter-qt6 --test-mode --theme "$stage"
    exit 0
fi

echo "Installing the DeloWay login theme to $DEST (needs sudo)…"
sudo install -d "$DEST" /etc/sddm.conf.d
sudo rm -rf "$DEST"/*
sudo install -m 644 "$stage"/* "$DEST/"
printf '[Theme]\nCurrent=deloway\n' | sudo tee "$CONF" >/dev/null

# SDDM's greeter runs on X11 and takes its layouts from the system keymap. English first,
# so the password field starts in a Latin layout; Alt+Shift switches, as in the session.
if command -v localectl >/dev/null; then
    case ",$layouts," in *,us,*) ordered="us${layouts:+,}$(tr ',' '\n' <<<"$layouts" | grep -vx us | paste -sd,)";; *) ordered="$layouts";; esac
    ordered="${ordered%,}"
    echo "Login screen keyboard layouts: $ordered (localectl set-x11-keymap)"
    sudo localectl set-x11-keymap "$ordered" "" "" grp:alt_shift_toggle || true
fi

echo "Done. You will see it at the next login (or: sudo systemctl restart sddm, which ends this session)."
