#!/usr/bin/env python3
"""
DeloWay Desktop - Dynamic System Theme Application Engine
Reads the active theme (shell/theme/themes|pack/<id>.json via deloway_themes) and deloway.json,
generating consistent, atomic GTK 3.0, GTK 4.0 (libadwaita), Thunar, Qt/KDE, kitty and gsettings
themes. Every file and setting it changes is backed up first (deloway_theme_backup);
--revert restores them exactly.
"""

import sys
import os
import json
import time
import shlex
import signal
import re
import subprocess
import argparse
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import deloway_dolphin  # noqa: E402
import deloway_themes  # noqa: E402
import deloway_theme_backup as backup  # noqa: E402
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import deloway_hypr  # noqa: E402  (classic hyprctl keyword/dispatch on Hyprland 0.56 and 0.57+)


def get_gsettings_value(key: str) -> str:
    """Read an org.gnome.desktop.interface gsettings key cleanly."""
    try:
        res = subprocess.run(
            ["gsettings", "get", "org.gnome.desktop.interface", key],
            capture_output=True,
            text=True,
            check=True
        )
        val = res.stdout.strip()
        if (val.startswith("'") and val.endswith("'")) or (val.startswith('"') and val.endswith('"')):
            val = val[1:-1]
        return val
    except Exception as e:
        print(f"[deloway-theme] Warning: Failed to get gsettings {key}: {e}", file=sys.stderr)
        return ""


def icon_theme_dirs() -> list:
    """Icon theme search path, in XDG order (~/.local/share/icons, ~/.icons, $XDG_DATA_DIRS)."""
    home = Path.home()
    data_home = Path(os.environ.get("XDG_DATA_HOME") or home / ".local" / "share")
    data_dirs = os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share"
    return [data_home / "icons", home / ".icons"] + [Path(d) / "icons" for d in data_dirs.split(":") if d]


def icon_theme_installed(name: str) -> bool:
    return bool(name) and any((d / name / "index.theme").is_file() for d in icon_theme_dirs())


def resolve_icon_theme(is_dark: bool) -> str:
    """The DeloWay icon theme for the mode, or the closest installed fallback.

    Reversal-black(-dark) comes from packaging/deloway-icon-theme (install.sh). If it is
    missing, fall back to another Reversal variant, then Breeze, then Adwaita, and say so.
    """
    if is_dark:
        chain = ["Reversal-black-dark", "Reversal-dark", "breeze-dark", "Adwaita"]
    else:
        chain = ["Reversal-black", "Reversal", "breeze", "Adwaita"]
    for name in chain:
        if icon_theme_installed(name):
            if name != chain[0]:
                print(f"[deloway-theme] Icon theme '{chain[0]}' is not installed; using '{name}'. "
                      "Run install.sh to install deloway-icon-theme.", file=sys.stderr)
            return name
    return chain[0]


def set_gsettings_value(key: str, val: str, dry_run: bool = False):
    """Set an org.gnome.desktop.interface gsettings key only if different."""
    current = get_gsettings_value(key)
    if current == str(val):
        return
    if not dry_run:
        _record_gsetting("org.gnome.desktop.interface", key)
    if dry_run:
        print(f"[dry-run] gsettings set org.gnome.desktop.interface {key} '{val}' (current: '{current}')")
    else:
        try:
            subprocess.run(
                ["gsettings", "set", "org.gnome.desktop.interface", key, str(val)],
                check=True
            )
            print(f"[deloway-theme] gsettings set {key} -> {val}")
        except Exception as e:
            print(f"[deloway-theme] Error setting gsettings {key}: {e}", file=sys.stderr)


def _record_gsetting(schema: str, key: str):
    """Back up a key's current value (GVariant text) before the first change."""
    try:
        r = subprocess.run(["gsettings", "get", schema, key], capture_output=True, text=True, timeout=3)
        if r.returncode == 0:
            backup.record_setting(schema, key, r.stdout.strip())
    except (OSError, subprocess.SubprocessError):
        pass


def session_pids(name: str) -> list:
    """PIDs of `name` processes that belong to THIS session (same user and same HOME).
    A nested or sandboxed session must never signal or quit the real session's apps."""
    uid, home = os.getuid(), os.environ.get("HOME", "")
    pids = []
    for p in os.listdir("/proc"):
        if not p.isdigit():
            continue
        try:
            if os.stat(f"/proc/{p}").st_uid != uid:
                continue
            with open(f"/proc/{p}/comm", encoding="utf-8") as f:
                if f.read().strip() != name:
                    continue
            with open(f"/proc/{p}/environ", "rb") as f:
                env = dict(kv.split(b"=", 1) for kv in f.read().split(b"\0") if b"=" in kv)
            if env.get(b"HOME", b"").decode(errors="replace") == home:
                pids.append(int(p))
        except (OSError, ValueError):
            continue
    return pids


def atomic_write_if_changed(target_path: Path, content: str, dry_run: bool = False) -> bool:
    """Write content to target_path atomically only if content has changed."""
    if not dry_run:
        target_path.parent.mkdir(parents=True, exist_ok=True)

    if target_path.exists():
        try:
            existing = target_path.read_text(encoding="utf-8")
            if existing == content:
                return False
        except Exception:
            pass

    if dry_run:
        print(f"[dry-run] Would update: {target_path} ({len(content)} bytes)")
        return True

    backup.record(target_path)
    temp_path = target_path.with_name(f"{target_path.name}.tmp.{os.getpid()}")
    try:
        temp_path.write_text(content, encoding="utf-8")
        os.replace(temp_path, target_path)
        print(f"[deloway-theme] Updated: {target_path}")
        return True
    except Exception as e:
        if temp_path.exists():
            temp_path.unlink()
        print(f"[deloway-theme] Error writing {target_path}: {e}", file=sys.stderr)
        return False


def build_gtk_css(theme: dict) -> str:
    """Generate dynamic GTK CSS with libadwaita named colors and component styles from an
    expanded theme (deloway_themes.load)."""
    mode = theme["mode"]
    is_dark = mode in ("dark", "glass")
    colors = theme["colors"]

    # Strict Monochrome Tokens derived from single source of truth
    if mode == "glass":
        # OLED Glass Translucent Mode (85% Black + Compositor Dual-pass Blur)
        bg_alpha = colors.get("backgroundAlpha", 0.85)
        window_bg = f"rgba(0, 0, 0, {bg_alpha})"
        window_fg = colors.get("text", "#ffffff")
        view_bg = f"rgba(0, 0, 0, {bg_alpha})"
        view_fg = colors.get("text", "#ffffff")
        sidebar_bg = f"rgba(10, 10, 10, {bg_alpha * 0.76:.2f})"
        sidebar_fg = colors.get("text", "#ffffff")
        headerbar_bg = f"rgba(10, 10, 10, {bg_alpha * 0.88:.2f})"
        headerbar_fg = colors.get("text", "#ffffff")
        headerbar_border = "rgba(255, 255, 255, 0.12)"
        card_bg = "rgba(20, 20, 20, 0.65)"
        popover_bg = colors.get("surfaceElevated", "#141414")
        dialog_bg = colors.get("surfaceElevated", "#141414")
        border = "rgba(255, 255, 255, 0.12)"
        text_muted = colors.get("textMuted", "#8e8e8e")
    elif is_dark:
        # OLED Pure Black & Neutral Elevated Surfaces
        window_bg = colors.get("background", "#000000")
        window_fg = colors.get("text", "#ffffff")
        view_bg = colors.get("background", "#000000")
        view_fg = colors.get("text", "#ffffff")
        sidebar_bg = colors.get("backgroundAlt", "#0a0a0a")
        sidebar_fg = colors.get("text", "#ffffff")
        headerbar_bg = colors.get("backgroundAlt", "#0a0a0a")
        headerbar_fg = colors.get("text", "#ffffff")
        headerbar_border = colors.get("border", "#222222")
        card_bg = colors.get("surfaceCard", "#111111")
        popover_bg = colors.get("surfaceElevated", "#111111")
        dialog_bg = colors.get("surfaceElevated", "#111111")
        border = colors.get("border", "#222222")
        text_muted = colors.get("textMuted", "#888888")
    else:
        # Crisp High-Contrast Light Mode
        window_bg = colors.get("surface", "#ffffff")
        window_fg = colors.get("text", "#0f172a")
        view_bg = colors.get("surface", "#ffffff")
        view_fg = colors.get("text", "#0f172a")
        sidebar_bg = colors.get("background", "#f8fafc")
        sidebar_fg = colors.get("text", "#0f172a")
        headerbar_bg = colors.get("background", "#f8fafc")
        headerbar_fg = colors.get("text", "#0f172a")
        headerbar_border = colors.get("borderSubtle", "#e2e8f0")
        card_bg = colors.get("surface", "#ffffff")
        popover_bg = colors.get("surface", "#ffffff")
        dialog_bg = colors.get("surface", "#ffffff")
        border = colors.get("border", "#d5dbe6")
        text_muted = colors.get("textMuted", "#64748b")

    # Neutral Contrast Active/Selection
    sel_bg = colors.get("accent", "#ffffff" if is_dark else "#0f172a")
    sel_fg = colors.get("accentText", "#000000" if is_dark else "#ffffff")

    # Translucent row selection matching Notch/Capsule cards
    sel_fill = colors.get("selectionFill", "#ffffff" if is_dark else "#0f172a")
    sel_alpha = colors.get("selectionAlpha", 0.16 if is_dark else 0.12)
    sel_border = colors.get("selectionBorder", "#ffffff" if is_dark else "#0f172a")
    sel_border_alpha = colors.get("selectionBorderAlpha", 0.35 if is_dark else 0.25)
    hover_fill = colors.get("hoverFill", "#ffffff" if is_dark else "#0f172a")
    hover_alpha = colors.get("hoverAlpha", 0.08 if is_dark else 0.06)

    thunar_row_sel_bg = f"alpha({sel_fill}, {sel_alpha})"
    thunar_row_sel_fg = colors.get("textPrimary", "#ffffff" if is_dark else "#0f172a")
    thunar_row_sel_border = f"alpha({sel_border}, {sel_border_alpha})"
    thunar_row_hover_bg = f"alpha({hover_fill}, {hover_alpha})"

    # Semantic Status Indicators (strictly constrained)
    destructive = colors.get("urgent", "#ef4444")
    warning = colors.get("warning", "#f59e0b" if is_dark else "#d97706")
    success = colors.get("success", "#10b981")

    return f"""/* ========================================================================== */
/* DeloWay Dynamic GTK Stylesheet (Generated by deloway-theme-apply.py)        */
/* Mode: {mode:<10}  Identity: Strict Monochrome (OLED / Light)           */
/* ========================================================================== */

/* --- Libadwaita & Standard GTK Named Colors --- */
@define-color theme_bg_color {window_bg};
@define-color theme_fg_color {window_fg};
@define-color theme_base_color {sidebar_bg};
@define-color theme_selected_bg_color {thunar_row_sel_bg};
@define-color theme_selected_fg_color {thunar_row_sel_fg};
@define-color accent_color {sel_bg};
@define-color accent_bg_color {sel_bg};
@define-color accent_fg_color {sel_fg};
@define-color window_bg_color {window_bg};
@define-color window_fg_color {window_fg};
@define-color view_bg_color {view_bg};
@define-color view_fg_color {view_fg};
@define-color headerbar_bg_color {headerbar_bg};
@define-color headerbar_fg_color {headerbar_fg};
@define-color headerbar_border_color {headerbar_border};
@define-color sidebar_bg_color {sidebar_bg};
@define-color sidebar_fg_color {sidebar_fg};
@define-color card_bg_color {card_bg};
@define-color card_fg_color {window_fg};
@define-color popover_bg_color {popover_bg};
@define-color popover_fg_color {window_fg};
@define-color dialog_bg_color {dialog_bg};
@define-color borders {border};
@define-color border_color {border};
@define-color text_muted {text_muted};

/* Unfocused / Backdrop Theme Named Colors (prevent white fallback in Thunar) */
@define-color theme_unfocused_selected_bg_color {thunar_row_sel_bg};
@define-color theme_unfocused_selected_fg_color {thunar_row_sel_fg};
@define-color theme_unfocused_bg_color {window_bg};
@define-color theme_unfocused_fg_color {window_fg};
@define-color theme_unfocused_base_color {sidebar_bg};
@define-color theme_unfocused_view_bg_color {view_bg};
@define-color theme_unfocused_text_color {view_fg};

/* Semantic status indicators */
@define-color destructive_color {destructive};
@define-color destructive_bg_color {destructive};
@define-color destructive_fg_color #ffffff;
@define-color warning_color {warning};
@define-color warning_bg_color {warning};
@define-color warning_fg_color #000000;
@define-color success_color {success};
@define-color success_bg_color {success};
@define-color success_fg_color #ffffff;

/* --- Global Window & Container Styling --- */
window, dialog {{
    background-color: @window_bg_color;
    color: @window_fg_color;
}}

headerbar {{
    background-color: @headerbar_bg_color;
    border-bottom: 1px solid @headerbar_border_color;
    color: @headerbar_fg_color;
}}

menubar, .menubar {{
    background-color: @headerbar_bg_color;
    color: @headerbar_fg_color;
    border-bottom: 1px solid @headerbar_border_color;
}}

menu, .menu, .context-menu, .csd menu, .csd .menu, .csd .context-menu, popover, popover.menu, window.popup {{
    background-color: @popover_bg_color;
    color: @popover_fg_color;
    border: 1px solid @border_color;
    border-radius: 8px;
    padding: 4px;
    box-shadow: 0 8px 24px rgba(0, 0, 0, 0.60);
}}

menuitem, .menuitem {{
    border-radius: 6px;
    padding: 4px 8px;
    color: @popover_fg_color;
}}

menuitem:hover, menuitem:selected, .menuitem:hover, .menuitem:selected {{
    background-color: @theme_selected_bg_color;
    color: @theme_selected_fg_color;
}}

tooltip {{
    background-color: @popover_bg_color;
    border: 1px solid @border_color;
    border-radius: 6px;
    color: @popover_fg_color;
    padding: 4px 8px;
    box-shadow: 0 4px 16px rgba(0, 0, 0, 0.45);
}}

/* Global Selection */
:selected {{
    background-color: @theme_selected_bg_color;
    color: @theme_selected_fg_color;
}}

/* High-contrast text input selection */
entry selection,
entry selection:focus,
entry:focus selection,
textview text selection {{
    background-color: {sel_bg};
    color: {sel_fg};
}}

/* ========================================================================== */
/* Thunar File Manager — Deep Monochrome OLED Styling                         */
/* ========================================================================== */

window.thunar, window#thunar-window, .thunar window {{
    background-color: @theme_bg_color;
    color: @theme_fg_color;
}}

/* Sidebar (Shortcuts & Treeview) */
window.thunar .sidebar,
window#thunar-window .sidebar,
.thunar scrolledwindow.sidebar,
.thunar .shortcuts-pane,
window.thunar .shortcuts-pane,
window.thunar .sidebar treeview,
.thunar .sidebar treeview {{
    background-color: @sidebar_bg_color;
    color: @sidebar_fg_color;
}}

/* Direction-aware sidebar borders for RTL and LTR */
window.thunar:dir(rtl) .sidebar,
window#thunar-window:dir(rtl) .sidebar,
.thunar:dir(rtl) scrolledwindow.sidebar,
.thunar:dir(rtl) .shortcuts-pane {{
    border-left: 1px solid @border_color;
    border-right: none;
}}

window.thunar:dir(ltr) .sidebar,
window#thunar-window:dir(ltr) .sidebar,
.thunar:dir(ltr) scrolledwindow.sidebar,
.thunar:dir(ltr) .shortcuts-pane {{
    border-right: 1px solid @border_color;
    border-left: none;
}}

window.thunar .sidebar treeview.view row,
window.thunar .sidebar row,
.thunar .sidebar treeview.view row,
.thunar .sidebar row {{
    min-height: 32px;
    margin: 1px 6px;
    padding: 4px 10px;
    border-radius: 8px;
    border: 1px solid transparent;
}}

window.thunar .sidebar treeview.view row image,
window.thunar .sidebar row image,
.thunar .sidebar image {{
    min-width: 16px;
    min-height: 16px;
}}

window.thunar .sidebar treeview.view row:hover,
window.thunar .sidebar row:hover,
.thunar .sidebar row:hover {{
    background-color: {thunar_row_hover_bg};
    border-color: transparent;
}}

window.thunar .sidebar treeview.view row:selected,
window.thunar .sidebar treeview.view row:selected:backdrop,
window.thunar .sidebar treeview.view row:backdrop:selected,
window.thunar .sidebar row:selected,
window.thunar .sidebar row:selected:backdrop,
window.thunar .sidebar row:backdrop:selected,
window.thunar .sidebar treeview:selected,
window.thunar .sidebar treeview:selected:backdrop,
.thunar .sidebar treeview.view row:selected,
.thunar .sidebar treeview.view row:selected:backdrop,
.thunar .sidebar row:selected,
.thunar .sidebar row:selected:backdrop {{
    background-color: {thunar_row_sel_bg};
    color: {thunar_row_sel_fg};
    border: 1px solid {thunar_row_sel_border};
    border-radius: 8px;
}}

/* Main File View (Grid, Compact & Detailed List) */
window.thunar .standard-view,
window.thunar .view,
window.thunar ExoIconView,
window.thunar ExoIconView.view,
window.thunar XfceIconView,
window.thunar XfceIconView.view,
window.thunar iconview,
window.thunar iconview.view,
window.thunar exo-icon-view,
window.thunar treeview.view,
.thunar .standard-view,
.thunar ExoIconView,
.thunar ExoIconView.view,
.thunar XfceIconView,
.thunar XfceIconView.view,
.thunar iconview,
.thunar exo-icon-view,
.thunar treeview.view {{
    background-color: {"transparent" if mode == "glass" else "@view_bg_color"};
    color: @view_fg_color;
}}

/* Cells and Rows Base */
window.thunar .view.cell,
window.thunar .standard-view .cell,
window.thunar ExoIconView .cell,
window.thunar XfceIconView .cell,
window.thunar treeview.view row {{
    border-radius: 8px;
    border: 1px solid transparent;
}}

/* Hover State */
window.thunar .standard-view:hover,
window.thunar .standard-view .cell:hover,
window.thunar .view:hover,
window.thunar .view.cell:hover,
window.thunar ExoIconView:hover,
window.thunar ExoIconView .cell:hover,
window.thunar XfceIconView:hover,
window.thunar XfceIconView .cell:hover,
window.thunar iconview:hover,
window.thunar exo-icon-view:hover,
window.thunar treeview.view:hover,
window.thunar treeview.view row:hover,
.thunar .standard-view:hover,
.thunar .standard-view .cell:hover,
.thunar ExoIconView:hover,
.thunar XfceIconView:hover,
.thunar treeview.view row:hover {{
    background-color: {thunar_row_hover_bg};
    border-color: transparent;
}}

/* Selected State - Icon View & List View (Active & Backdrop) */
.standard-view:selected,
.standard-view:selected:focus,
.standard-view:selected:backdrop,
.standard-view:backdrop:selected,
.standard-view .view:selected,
.standard-view .view:selected:focus,
.standard-view .view:selected:backdrop,
.standard-view .view:backdrop:selected,
.standard-view .cell:selected,
.standard-view .cell:selected:backdrop,
.standard-view treeview.view:selected,
.standard-view treeview.view:selected:backdrop,
ExoIconView:selected,
ExoIconView:selected:focus,
ExoIconView:selected:backdrop,
ExoIconView:backdrop:selected,
ExoIconView.view:selected,
ExoIconView.view:selected:focus,
ExoIconView.view:selected:backdrop,
ExoIconView.view:backdrop:selected,
ExoIconView .cell:selected,
ExoIconView .cell:selected:backdrop,
XfceIconView:selected,
XfceIconView:selected:focus,
XfceIconView:selected:backdrop,
XfceIconView:backdrop:selected,
XfceIconView.view:selected,
XfceIconView.view:selected:focus,
XfceIconView.view:selected:backdrop,
XfceIconView.view:backdrop:selected,
XfceIconView .cell:selected,
XfceIconView .cell:selected:backdrop,
iconview:selected,
iconview:selected:backdrop,
exo-icon-view:selected,
exo-icon-view:selected:backdrop,
window.thunar .standard-view:selected,
window.thunar .standard-view:selected:focus,
window.thunar .standard-view:selected:backdrop,
window.thunar .standard-view:backdrop:selected,
.thunar .standard-view:selected,
.thunar .standard-view:selected:focus,
.thunar .standard-view:selected:backdrop,
.thunar .standard-view:backdrop:selected,
window.thunar .standard-view .view:selected,
window.thunar .standard-view .view:selected:backdrop,
window.thunar .standard-view .cell:selected,
window.thunar .standard-view .cell:selected:backdrop,
window.thunar .standard-view treeview.view:selected,
window.thunar .standard-view treeview.view:selected:backdrop,
window.thunar .view:selected,
window.thunar .view:selected:backdrop,
window.thunar .view.cell:selected,
window.thunar .view.cell:selected:backdrop,
window.thunar ExoIconView:selected,
window.thunar ExoIconView:selected:backdrop,
window.thunar ExoIconView.view:selected,
window.thunar ExoIconView.view:selected:backdrop,
window.thunar ExoIconView .cell:selected,
window.thunar ExoIconView .cell:selected:backdrop,
window.thunar XfceIconView:selected,
window.thunar XfceIconView:selected:backdrop,
window.thunar XfceIconView.view:selected,
window.thunar XfceIconView.view:selected:backdrop,
window.thunar XfceIconView .cell:selected,
window.thunar XfceIconView .cell:selected:backdrop,
window.thunar iconview:selected,
window.thunar iconview:selected:backdrop,
window.thunar exo-icon-view:selected,
window.thunar exo-icon-view:selected:backdrop,
window.thunar treeview.view:selected,
window.thunar treeview.view:selected:backdrop,
window.thunar treeview.view row:selected,
window.thunar treeview.view row:selected:backdrop,
.thunar .standard-view .view:selected,
.thunar .standard-view .cell:selected,
.thunar .standard-view .cell:selected:backdrop,
.thunar .view.cell:selected,
.thunar .view.cell:selected:backdrop,
.thunar ExoIconView:selected,
.thunar ExoIconView:selected:backdrop,
.thunar XfceIconView:selected,
.thunar XfceIconView:selected:backdrop,
.thunar exo-icon-view:selected,
.thunar exo-icon-view:selected:backdrop,
.thunar treeview.view:selected,
.thunar treeview.view:selected:backdrop,
.thunar treeview.view row:selected,
.thunar treeview.view row:selected:backdrop {{
    background-color: {thunar_row_sel_bg};
    color: {thunar_row_sel_fg};
    border: 1px solid {thunar_row_sel_border};
    border-radius: 8px;
    outline: none;
}}

/* Text Selection Contrast Rules (Ensures filename text is 100% visible on selection) */
.standard-view text,
.standard-view .cell text,
ExoIconView text,
ExoIconView.view text,
ExoIconView .cell text,
XfceIconView text,
XfceIconView.view text,
XfceIconView .cell text,
iconview text,
exo-icon-view text,
window.thunar .standard-view text,
window.thunar .view text,
window.thunar ExoIconView text,
window.thunar XfceIconView text,
window.thunar treeview.view text,
.thunar .standard-view text,
.thunar ExoIconView text,
.thunar XfceIconView text,
.thunar treeview.view text {{
    color: @view_fg_color;
    background-color: transparent;
}}

.standard-view text:selected,
.standard-view text:selected:backdrop,
.standard-view text:backdrop:selected,
.standard-view .cell text:selected,
.standard-view .cell text:selected:backdrop,
.standard-view .view text:selected,
.standard-view .view text:selected:backdrop,
.standard-view .view.cell text:selected,
.standard-view .view.cell text:selected:backdrop,
ExoIconView text:selected,
ExoIconView text:selected:backdrop,
ExoIconView:backdrop text:selected,
ExoIconView.view text:selected,
ExoIconView.view text:selected:backdrop,
ExoIconView .cell text:selected,
ExoIconView .cell text:selected:backdrop,
XfceIconView text:selected,
XfceIconView text:selected:backdrop,
XfceIconView:backdrop text:selected,
XfceIconView.view text:selected,
XfceIconView.view text:selected:backdrop,
XfceIconView .cell text:selected,
XfceIconView .cell text:selected:backdrop,
iconview text:selected,
iconview text:selected:backdrop,
exo-icon-view text:selected,
exo-icon-view text:selected:backdrop,
window.thunar .standard-view text:selected,
window.thunar .standard-view text:selected:backdrop,
window.thunar .standard-view text:backdrop:selected,
window.thunar .standard-view .cell text:selected,
window.thunar .standard-view .cell text:selected:backdrop,
window.thunar .view text:selected,
window.thunar .view text:selected:backdrop,
window.thunar .view.cell text:selected,
window.thunar .view.cell text:selected:backdrop,
window.thunar .cell text:selected,
window.thunar .cell text:selected:backdrop,
window.thunar ExoIconView text:selected,
window.thunar ExoIconView text:selected:backdrop,
window.thunar ExoIconView.view text:selected,
window.thunar ExoIconView.view text:selected:backdrop,
window.thunar ExoIconView .cell text:selected,
window.thunar ExoIconView .cell text:selected:backdrop,
window.thunar XfceIconView text:selected,
window.thunar XfceIconView text:selected:backdrop,
window.thunar XfceIconView.view text:selected,
window.thunar XfceIconView.view text:selected:backdrop,
window.thunar iconview text:selected,
window.thunar iconview text:selected:backdrop,
window.thunar exo-icon-view text:selected,
window.thunar exo-icon-view text:selected:backdrop,
window.thunar treeview.view text:selected,
window.thunar treeview.view text:selected:backdrop,
window.thunar treeview.view row:selected text,
window.thunar treeview.view row:selected:backdrop text,
.thunar .standard-view text:selected,
.thunar .standard-view text:selected:backdrop,
.thunar ExoIconView text:selected,
.thunar ExoIconView text:selected:backdrop,
.thunar XfceIconView text:selected,
.thunar XfceIconView text:selected:backdrop,
.thunar treeview.view text:selected,
.thunar treeview.view text:selected:backdrop,
.thunar treeview.view row:selected text,
.thunar treeview.view row:selected:backdrop text {{
    color: {thunar_row_sel_fg};
    background-color: transparent;
}}

/* Fallback override for any selected widget inside Thunar */
window.thunar :selected,
window.thunar :selected:backdrop,
.thunar :selected,
.thunar :selected:backdrop {{
    color: {thunar_row_sel_fg};
}}

/* Inline File Rename Entry */
window.thunar .standard-view entry,
window.thunar ExoIconView entry,
window.thunar XfceIconView entry,
window.thunar treeview.view entry,
.thunar .standard-view entry,
.thunar ExoIconView entry,
.thunar XfceIconView entry {{
    background-color: @card_bg_color;
    color: @theme_fg_color;
    border: 1px solid {thunar_row_sel_border};
    border-radius: 6px;
    padding: 2px 6px;
}}

window.thunar .standard-view entry selection,
window.thunar ExoIconView entry selection,
window.thunar XfceIconView entry selection,
.thunar .standard-view entry selection {{
    background-color: {sel_bg};
    color: {sel_fg};
}}

/* Detailed List View Column Headers */
window.thunar treeview.view header button,
.thunar treeview.view header button {{
    background-color: @headerbar_bg_color;
    color: @text_muted;
    font-weight: 600;
    padding: 4px 8px;
    border: none;
    border-bottom: 1px solid @border_color;
}}

window.thunar treeview.view header button:hover,
.thunar treeview.view header button:hover {{
    color: @theme_fg_color;
    background-color: alpha(@theme_selected_bg_color, 0.08);
}}

/* Rubberband Selection */
window.thunar rubberband,
window.thunar .rubberband,
.thunar rubberband,
.thunar .rubberband,
window.thunar ExoIconView rubberband,
window.thunar ExoIconView .rubberband,
window.thunar XfceIconView rubberband,
window.thunar XfceIconView .rubberband {{
    background-color: {thunar_row_sel_bg};
    border: 1px solid {thunar_row_sel_border};
    border-radius: 4px;
}}

/* Transparent intermediate containers so window background shows through */
window.thunar notebook,
window.thunar notebook stack,
window.thunar paned,
window.thunar grid,
window.thunar box {{
    background-color: transparent;
}}

/* Location Bar & Pathbar */
window.thunar .location-bar,
window.thunar .path-bar,
window.thunar toolbar.location-bar,
.thunar .location-bar {{
    background-color: @headerbar_bg_color;
    border-bottom: 1px solid @border_color;
    padding: 4px 8px;
}}

window.thunar .path-bar button,
.thunar .path-bar button {{
    background-color: transparent;
    border: 1px solid transparent;
    border-radius: 8px;
    padding: 4px 10px;
    color: @headerbar_fg_color;
    font-weight: 500;
}}

window.thunar .path-bar button:hover,
.thunar .path-bar button:hover {{
    background-color: alpha(@theme_selected_bg_color, 0.08);
    border-color: @border_color;
}}

window.thunar .path-bar button:checked,
window.thunar .path-bar button:active,
.thunar .path-bar button:checked {{
    background-color: @theme_selected_bg_color;
    color: @theme_selected_fg_color;
    border-color: @theme_selected_bg_color;
}}

window.thunar .path-bar button:dir(rtl),
.thunar .path-bar button:dir(rtl) {{
    margin-left: 2px;
    margin-right: 0;
}}

window.thunar .path-bar button:dir(ltr),
.thunar .path-bar button:dir(ltr) {{
    margin-right: 2px;
    margin-left: 0;
}}

/* Toolbar */
window.thunar toolbar,
.thunar toolbar {{
    background-color: @headerbar_bg_color;
    border-bottom: 1px solid @border_color;
    padding: 3px 6px;
}}

window.thunar toolbar button,
.thunar toolbar button {{
    background-color: transparent;
    border: 1px solid transparent;
    border-radius: 8px;
    padding: 4px 8px;
    color: @headerbar_fg_color;
}}

window.thunar toolbar:dir(rtl) button,
.thunar toolbar:dir(rtl) button {{
    margin-left: 2px;
    margin-right: 0;
}}

window.thunar toolbar:dir(ltr) button,
.thunar toolbar:dir(ltr) button {{
    margin-right: 2px;
    margin-left: 0;
}}

window.thunar toolbar button:hover,
.thunar toolbar button:hover {{
    background-color: alpha(@theme_selected_bg_color, 0.08);
    border-color: @border_color;
}}

window.thunar toolbar button:checked,
window.thunar toolbar button:active,
.thunar toolbar button:checked {{
    background-color: alpha(@theme_selected_bg_color, 0.16);
    color: @headerbar_fg_color;
}}

/* Entries (Search & Path Input) */
window.thunar entry,
.thunar entry,
window.thunar .location-bar entry {{
    background-color: @view_bg_color;
    border: 1px solid @border_color;
    border-radius: 8px;
    color: @theme_fg_color;
    padding: 5px 10px;
}}

window.thunar entry:focus,
.thunar entry:focus {{
    border-color: @theme_selected_bg_color;
    outline: none;
}}

/* Paned Separator */
window.thunar paned > separator,
.thunar paned > separator,
.thunar .sidebar separator {{
    background-color: @border_color;
    min-width: 1px;
    min-height: 1px;
}}

/* Notebook Tabs (Split View & Multi-tab) */
window.thunar notebook,
.thunar notebook {{
    background-color: {"transparent" if mode == "glass" else "@theme_bg_color"};
}}

window.thunar notebook tab,
.thunar notebook tab {{
    background-color: @headerbar_bg_color;
    color: @headerbar_fg_color;
    padding: 5px 14px;
    border-radius: 8px 8px 0 0;
    border: none;
}}

window.thunar notebook tab:checked,
.thunar notebook tab:checked {{
    background-color: @view_bg_color;
    color: @theme_fg_color;
    border-bottom: 2px solid @theme_selected_bg_color;
}}

/* Statusbar */
window.thunar statusbar,
.thunar statusbar {{
    background-color: {"transparent" if mode == "glass" else "@sidebar_bg_color"};
    border-top: 1px solid @border_color;
    color: @text_muted;
    padding: 4px 12px;
    font-size: 11px;
}}

/* ========================================================================== */
/* Thunar File Manager — Menus, Context Menus, Submenus & Popovers           */
/* ========================================================================== */

/* Top-level Menu containers, Context Menus, Toolbar menus & Popovers */
window.thunar menu,
window#thunar-window menu,
.thunar menu,
window.thunar .menu,
.thunar .menu,
window.thunar .context-menu,
.thunar .context-menu,
window.thunar popover,
.thunar popover,
window.thunar popover.menu,
.thunar popover.menu,
window.thunar .location-bar menu,
.thunar .location-bar menu,
window.thunar .path-bar menu,
.thunar .path-bar menu,
window.thunar toolbar menu,
.thunar toolbar menu,
window.thunar combobox menu,
.thunar combobox menu,
window.thunar treeview.view header button menu,
.thunar treeview.view header button menu {{
    background-color: @popover_bg_color;
    color: @popover_fg_color;
    border: 1px solid @border_color;
    border-radius: 10px;
    padding: 6px;
    box-shadow: 0 10px 30px rgba(0, 0, 0, 0.65);
}}

/* Submenus (Nested menus e.g. File/Edit submenus in hamburger menu) */
window.thunar menu menu,
.thunar menu menu,
window.thunar .menu .menu,
.thunar .menu .menu {{
    background-color: @popover_bg_color;
    color: @popover_fg_color;
    border: 1px solid @border_color;
    border-radius: 10px;
    padding: 6px;
    box-shadow: 0 12px 34px rgba(0, 0, 0, 0.70);
}}

/* Menu Items inside Thunar */
window.thunar menuitem,
.thunar menuitem,
window.thunar menu menuitem,
.thunar menu menuitem,
window.thunar .context-menu menuitem,
.thunar .context-menu menuitem {{
    min-height: 26px;
    padding: 5px 12px;
    margin: 1px 2px;
    border-radius: 6px;
    border: 1px solid transparent;
    color: @popover_fg_color;
    font-weight: normal;
}}

/* Menu item hover and selected state */
window.thunar menuitem:hover,
window.thunar menuitem:selected,
.thunar menuitem:hover,
.thunar menuitem:selected,
window.thunar menu menuitem:hover,
window.thunar menu menuitem:selected,
.thunar menu menuitem:hover,
.thunar menu menuitem:selected {{
    background-color: {thunar_row_sel_bg};
    color: {thunar_row_sel_fg};
    border: 1px solid {thunar_row_sel_border};
}}

/* Disabled menu items */
window.thunar menuitem:disabled,
.thunar menuitem:disabled {{
    color: @text_muted;
    background-color: transparent;
    border-color: transparent;
}}

/* Menu Separators */
window.thunar menu separator,
.thunar menu separator,
window.thunar .context-menu separator,
.thunar .context-menu separator {{
    background-color: @border_color;
    min-height: 1px;
    margin: 4px 6px;
}}

/* Shortcuts / Accelerators (e.g. Ctrl+T, Ctrl+N, Ctrl+Q) */
window.thunar menuitem accelerator,
.thunar menuitem accelerator,
window.thunar menuitem .accelerator,
.thunar menuitem .accelerator {{
    color: @text_muted;
    font-size: 11px;
}}

window.thunar menuitem:hover accelerator,
window.thunar menuitem:selected accelerator,
.thunar menuitem:hover accelerator,
.thunar menuitem:selected accelerator {{
    color: {thunar_row_sel_fg};
}}

window.thunar menuitem:dir(rtl) accelerator,
.thunar menuitem:dir(rtl) accelerator {{
    margin-right: 22px;
    margin-left: 0;
}}

window.thunar menuitem:dir(ltr) accelerator,
.thunar menuitem:dir(ltr) accelerator {{
    margin-left: 22px;
    margin-right: 0;
}}

/* Submenu Arrow Indicators */
window.thunar menu menuitem arrow,
.thunar menu menuitem arrow {{
    min-width: 14px;
    min-height: 14px;
    color: @text_muted;
}}

window.thunar menu menuitem:hover arrow,
window.thunar menu menuitem:selected arrow,
.thunar menu menuitem:hover arrow,
.thunar menu menuitem:selected arrow {{
    color: {thunar_row_sel_fg};
}}

/* Tooltips */
window.thunar tooltip,
.thunar tooltip,
window.thunar tooltip.background,
.thunar tooltip.background {{
    background-color: @popover_bg_color;
    border: 1px solid @border_color;
    border-radius: 8px;
    color: @popover_fg_color;
    padding: 5px 10px;
    box-shadow: 0 4px 16px rgba(0, 0, 0, 0.50);
}}

/* Scrollbars */
window.thunar scrollbar,
.thunar scrollbar {{
    background-color: transparent;
}}

window.thunar scrollbar slider,
.thunar scrollbar slider {{
    min-width: 5px;
    min-height: 5px;
    border-radius: 8px;
    background-color: alpha(@border_color, 0.45);
}}

window.thunar scrollbar slider:hover,
.thunar scrollbar slider:hover {{
    min-width: 8px;
    min-height: 8px;
    background-color: alpha(@theme_selected_bg_color, 0.35);
}}

window.thunar scrollbar slider:hover,
.thunar scrollbar slider:hover {{
    background-color: @theme_selected_bg_color;
}}

/* Dialogs & Preferences */
window.thunar dialog,
dialog.thunar,
.thunar-dialog,
window.thunar .dialog-action-area,
window.thunar dialog.background,
window.thunar messagedialog {{
    background-color: @dialog_bg_color;
    color: @window_fg_color;
}}

window.thunar dialog notebook,
window.thunar dialog notebook stack {{
    background-color: @dialog_bg_color;
}}

window.thunar dialog notebook tab {{
    background-color: @sidebar_bg_color;
    border: 1px solid @border_color;
    border-radius: 6px 6px 0 0;
    padding: 4px 12px;
    color: @text_muted;
}}

window.thunar dialog notebook tab:checked {{
    background-color: @window_bg_color;
    border-bottom: 1px solid @window_bg_color;
    color: @window_fg_color;
    font-weight: bold;
}}

window.thunar dialog button,
.thunar-dialog button {{
    border-radius: 6px;
    border: 1px solid @border_color;
    background-color: @sidebar_bg_color;
    color: @window_fg_color;
    padding: 4px 12px;
}}

window.thunar dialog button:hover,
.thunar-dialog button:hover {{
    background-color: alpha(@theme_selected_bg_color, 0.12);
}}

window.thunar dialog button.suggested-action {{
    background-color: @accent_bg_color;
    color: @accent_fg_color;
    border-color: @accent_bg_color;
}}

window.thunar dialog button.destructive-action {{
    background-color: @destructive_color;
    color: #ffffff;
    border-color: @destructive_color;
}}
"""


# Settings → Windows → title-bar buttons. GNOME's layout string: left side ":" right side.
# Minimize is never offered: Hyprland has no minimize for a window to ask for.
WINDOW_BUTTON_LAYOUTS = {
    "maximize_close": "appmenu:maximize,close",
    "close": "appmenu:close",
    "none": "appmenu:",
}


def window_button_layout(u_cfg: dict) -> str:
    w = u_cfg.get("windows", {}) if isinstance(u_cfg.get("windows"), dict) else {}
    return WINDOW_BUTTON_LAYOUTS.get(str(w.get("windowButtons", "maximize_close")), WINDOW_BUTTON_LAYOUTS["maximize_close"])


def sync_window_buttons(layout: str, config_home: Path, dry_run: bool = False):
    """Apply the title-bar buttons everywhere GTK reads them: GSettings (live, through the
    settings portal, for GTK 3/4 and libadwaita) and both settings.ini files."""
    set_gsettings_raw("org.gnome.desktop.wm.preferences", "button-layout", layout, dry_run=dry_run)
    for ver in ("gtk-3.0", "gtk-4.0"):
        ini = config_home / ver / "settings.ini"
        try:
            text = ini.read_text(encoding="utf-8")
        except OSError:
            continue
        lines = [l for l in text.splitlines() if not l.startswith("gtk-decoration-layout=")]
        lines.append(f"gtk-decoration-layout={layout}")
        atomic_write_if_changed(ini, "\n".join(lines) + "\n", dry_run=dry_run)


def build_settings_ini(gtk_theme: str, icon_theme: str, cursor_theme: str, font_name: str, is_dark: bool,
                       decoration_layout: str = "appmenu:maximize,close") -> str:
    """Generate clean, unified settings.ini for GTK 3 and GTK 4."""
    prefer_dark_val = "1" if is_dark else "0"
    return f"""[Settings]
gtk-theme-name={gtk_theme}
gtk-icon-theme-name={icon_theme}
gtk-font-name={font_name}
gtk-cursor-theme-name={cursor_theme}
gtk-cursor-theme-size=24
gtk-application-prefer-dark-theme={prefer_dark_val}
gtk-xft-antialias=1
gtk-xft-hinting=1
gtk-xft-hintstyle=hintslight
gtk-xft-rgba=rgb
gtk-decoration-layout={decoration_layout}
"""


def generate_qt6ct_palette(theme: dict, config_home: Path, dry_run: bool = False):
    """Generate deloway.conf color scheme for qt6ct / qt5ct."""
    qt6ct_dir = config_home / "qt6ct" / "colors"
    if not dry_run:
        qt6ct_dir.mkdir(parents=True, exist_ok=True)
    target_conf = qt6ct_dir / "deloway.conf"

    mode = "dark" if theme["isDark"] else "light"
    q = theme["qt"]
    win_bg, win_fg = q["window_bg"], q["window_fg"]
    base_bg, base_fg = q["base_bg"], q["base_fg"]
    btn_bg, btn_fg = q["button_bg"], q["button_fg"]
    hl_bg, hl_fg = q["highlight_bg"], q["highlight_fg"]
    tip_bg, tip_fg = q["tooltip_bg"], q["tooltip_fg"]
    border = q["border"]

    conf_content = f"""[ColorScheme]
# DeloWay {"Strict Monochrome" if theme["group"] == "builtin" else theme["name"]["en"]} Qt Color Scheme
# Mode: {mode}
window_bg={win_bg}
window_fg={win_fg}
base_bg={base_bg}
base_fg={base_fg}
button_bg={btn_bg}
button_fg={btn_fg}
highlight_bg={hl_bg}
highlight_fg={hl_fg}
tooltip_bg={tip_bg}
tooltip_fg={tip_fg}
border={border}
active_colors={win_fg}, {btn_bg}, {win_bg}, {base_bg}, {border}, {border}, {base_fg}, {win_fg}, {btn_fg}, {base_bg}, {win_bg}, #000000, {hl_bg}, {hl_fg}, {hl_bg}, {hl_bg}, {base_bg}, #000000, {tip_bg}, {tip_fg}, {border}
inactive_colors={win_fg}, {btn_bg}, {win_bg}, {base_bg}, {border}, {border}, {base_fg}, {win_fg}, {btn_fg}, {base_bg}, {win_bg}, #000000, {hl_bg}, {hl_fg}, {hl_bg}, {hl_bg}, {base_bg}, #000000, {tip_bg}, {tip_fg}, {border}
disabled_colors={border}, {btn_bg}, {win_bg}, {base_bg}, {border}, {border}, {border}, {win_fg}, {border}, {base_bg}, {win_bg}, #000000, {border}, {win_bg}, {border}, {border}, {base_bg}, #000000, {tip_bg}, {tip_fg}, {border}
"""
    atomic_write_if_changed(target_conf, conf_content, dry_run=dry_run)


def reload_thunar_safely():
    """Reload Thunar daemon if running, without closing active user windows."""
    try:
        if not session_pids("thunar"):
            return  # Not running in this session

        # Check if any Thunar window is currently open in Hyprland
        hypr_proc = subprocess.run(["hyprctl", "clients", "-j"], capture_output=True, text=True)
        has_open_window = False
        if hypr_proc.returncode == 0:
            try:
                clients = json.loads(hypr_proc.stdout)
                for client in clients:
                    c_class = client.get("class", "").lower()
                    c_init = client.get("initialClass", "").lower()
                    if "thunar" in c_class or "thunar" in c_init:
                        has_open_window = True
                        break
            except Exception:
                pass

        if not has_open_window:
            subprocess.run(["thunar", "-q"], check=False)
            print("[deloway-theme] Reloaded Thunar daemon (no open windows).")
        else:
            print("[deloway-theme] Thunar windows are open: CSS reloaded live via GTK.")
    except Exception as e:
        print(f"[deloway-theme] Note on Thunar reload: {e}", file=sys.stderr)


def configure_thunar_defaults(dry_run: bool = False):
    """Ensure Thunar menubar is hidden permanently and toolbar hamburger menu is enabled."""
    try:
        # 1. Hide menubar permanently
        if dry_run:
            print("[dry-run] xfconf-query -c thunar -p /last-menubar-visible -t bool -s false --create")
        else:
            subprocess.run(
                ["xfconf-query", "-c", "thunar", "-p", "/last-menubar-visible", "-t", "bool", "-s", "false", "--create"],
                capture_output=True,
                check=False
            )

        # 2. Enable hamburger menu button in toolbar (menu:0 -> menu:1)
        proc = subprocess.run(
            ["xfconf-query", "-c", "thunar", "-p", "/last-toolbar-items"],
            capture_output=True,
            text=True,
            check=False
        )
        if proc.returncode == 0:
            current_items = proc.stdout.strip()
            if "menu:0" in current_items:
                new_items = current_items.replace("menu:0", "menu:1", 1)
                if dry_run:
                    print(f"[dry-run] xfconf-query -c thunar -p /last-toolbar-items -s '{new_items}'")
                else:
                    subprocess.run(
                        ["xfconf-query", "-c", "thunar", "-p", "/last-toolbar-items", "-s", new_items],
                        capture_output=True,
                        check=False
                    )
                    print("[deloway-theme] Enabled Thunar toolbar hamburger menu.")
            elif "menu:1" not in current_items:
                new_items = f"menu:1,{current_items}"
                if dry_run:
                    print(f"[dry-run] xfconf-query -c thunar -p /last-toolbar-items -s '{new_items}'")
                else:
                    subprocess.run(
                        ["xfconf-query", "-c", "thunar", "-p", "/last-toolbar-items", "-s", new_items],
                        capture_output=True,
                        check=False
                    )
                    print("[deloway-theme] Prepended Thunar toolbar hamburger menu.")
    except Exception as e:
        print(f"[deloway-theme] Note configuring Thunar defaults: {e}", file=sys.stderr)


# How each known file manager answers org.freedesktop.FileManager1 ("show in folder").
FILE_MANAGERS = {
    "thunar.desktop": ("/usr/bin/Thunar --gapplication-service", "thunar.service"),
    "org.gnome.Nautilus.desktop": ("/usr/bin/nautilus --gapplication-service", ""),
    "org.kde.dolphin.desktop": ("/usr/bin/dolphin --daemon", "plasma-dolphin.service"),
    "nemo.desktop": ("/usr/bin/nemo --no-default-window", ""),
}
FILE_MANAGER_ALIASES = {
    "thunar": "thunar.desktop", "nautilus": "org.gnome.Nautilus.desktop",
    "dolphin": "org.kde.dolphin.desktop", "nemo": "nemo.desktop", "pcmanfm": "pcmanfm.desktop",
}


def chosen_file_manager(u_cfg: dict) -> str:
    """Desktop file of the file manager picked in DeloWay (Settings → Default apps), if installed."""
    apps = u_cfg.get("defaultApps", {}) if isinstance(u_cfg.get("defaultApps"), dict) else {}
    wanted = str(apps.get("fileManager") or "thunar").strip()
    wanted = wanted[:-len(".desktop")] if wanted.endswith(".desktop") else wanted
    dirs = [data_home()] + [Path(d) for d in (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":") if d]
    for name in (FILE_MANAGER_ALIASES.get(wanted.lower(), ""), wanted + ".desktop", wanted.lower() + ".desktop"):
        if name and any((d / "applications" / name).is_file() for d in dirs):
            return name
    return "thunar.desktop"


def _remove_if_ours(path: Path, marker: str, dry_run: bool) -> bool:
    """Delete a file this engine wrote (recognised by marker); leave anyone else's alone."""
    try:
        if not path.is_file() or marker not in path.read_text(encoding="utf-8"):
            return False
    except OSError:
        return False
    if dry_run:
        print(f"[dry-run] Would remove: {path}")
        return True
    backup.record(path)
    path.unlink(missing_ok=True)
    print(f"[deloway-theme] Removed: {path}")
    return True


def sync_default_file_manager(u_cfg: dict, dry_run: bool = False):
    """Make the file manager chosen in DeloWay the system's one: folders, the trash and
    "show in folder" (org.freedesktop.FileManager1) all open in it. This used to force
    Thunar on every theme apply, whatever the user had picked."""
    desktop = chosen_file_manager(u_cfg)
    # 1. xdg-mime defaults (xdg-open on a folder or trash://)
    if not dry_run:
        backup.record(Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "mimeapps.list")
    for mime in ("inode/directory", "x-scheme-handler/trash"):
        if dry_run:
            print(f"[dry-run] xdg-mime default {desktop} {mime}")
        else:
            try:
                subprocess.run(["xdg-mime", "default", desktop, mime], capture_output=True, check=False)
            except Exception:
                pass

    # 2. D-Bus activation: several file managers install a FileManager1 service and the
    # bus picks one at random; the user-level file wins over all of them.
    exec_line, systemd_unit = FILE_MANAGERS.get(desktop, ("", ""))
    dbus_service_file = data_home() / "dbus-1" / "services" / "org.freedesktop.FileManager1.service"
    marker = "# Written by DeloWay"
    if exec_line:
        content = (f"{marker} (default file manager: {desktop})\n"
                   "[D-BUS Service]\n"
                   "Name=org.freedesktop.FileManager1\n"
                   f"Exec={exec_line}\n"
                   + (f"SystemdService={systemd_unit}\n" if systemd_unit else ""))
        # Files from before the marker existed are recognised by their Thunar line.
        if dbus_service_file.is_file() and marker not in dbus_service_file.read_text(encoding="utf-8", errors="replace") \
                and "Thunar --gapplication-service" not in dbus_service_file.read_text(encoding="utf-8", errors="replace"):
            print(f"[deloway-theme] Keeping {dbus_service_file} (not written by DeloWay)")
        else:
            atomic_write_if_changed(dbus_service_file, content, dry_run=dry_run)
    else:
        _remove_if_ours(dbus_service_file, marker, dry_run) or \
            _remove_if_ours(dbus_service_file, "Thunar --gapplication-service", dry_run)

    # 3. Arch's Dolphin service points the bus at plasma-dolphin.service: send that to the
    # chosen app too, unless the chosen app is Dolphin itself.
    systemd_user_dir = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "systemd" / "user"
    dolphin_override = systemd_user_dir / "plasma-dolphin.service"
    changed = False
    if exec_line and desktop != "org.kde.dolphin.desktop":
        content = (
            "[Unit]\n"
            f"Description=DeloWay default file manager ({desktop}) for FileManager1\n\n"
            "[Service]\n"
            "ExecStart=\n"
            f"ExecStart={exec_line}\n"
            "BusName=org.freedesktop.FileManager1\n"
        )
        changed = atomic_write_if_changed(dolphin_override, content, dry_run=dry_run)
    else:
        changed = _remove_if_ours(dolphin_override, "BusName=org.freedesktop.FileManager1", dry_run)
    if changed and not dry_run:
        try:
            subprocess.run(["systemctl", "--user", "daemon-reload"], capture_output=True, check=False)
        except Exception:
            pass


def get_font_name_with_scale(scale: float, base_font_descriptor: str) -> str:
    """Compute font string reflecting scale factor (0.85, 1.0, 1.15)."""
    base_size = 11
    calc_size = max(8, min(20, round(base_size * scale)))

    if "@opsz" in base_font_descriptor:
        # Match 'Family Style Size @opsz=Size,wght=Weight'
        m = re.match(r'^(.*?)\s+\d+\s+(@.*)$', base_font_descriptor)
        if m:
            family_style = m.group(1)
            # update opsz if present
            extra = re.sub(r'opsz=\d+', f'opsz={calc_size}', m.group(2))
            return f"{family_style} {calc_size} {extra}"

    # Simple fallback: replace or append size
    m = re.match(r'^(.*?)\s+\d+$', base_font_descriptor)
    if m:
        return f"{m.group(1)} {calc_size}"

    return f"{base_font_descriptor} {calc_size}"


def sync_system_language(ui_lang: str, dry_run: bool = False):
    """Sync session language environment (Hyprland, D-Bus, systemd) with DeloWay UI language."""
    # Same value as deloway-locale-apply.py (keeps an English fallback for untranslated strings)
    lang_val = "ar:en" if ui_lang == "ar" else "en_US:en"
    if dry_run:
        print(f"[deloway-theme] [DRY RUN] Would set LANGUAGE={lang_val}")
        return

    # 1. Update Hyprland environment keyword for all future dispatched execs
    try:
        deloway_hypr.keyword("env", f"LANGUAGE,{lang_val}")
    except Exception as e:
        print(f"[deloway-theme] Note setting Hyprland env: {e}", file=sys.stderr)

    # 2. Update D-Bus & systemd user session activation environment
    try:
        subprocess.run(["dbus-update-activation-environment", "--systemd", f"LANGUAGE={lang_val}"], check=False, capture_output=True)
    except Exception as e:
        print(f"[deloway-theme] Note setting dbus activation env: {e}", file=sys.stderr)

    # 3. Write persistent environment.d config for user session
    try:
        env_d = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "environment.d"
        env_d.mkdir(parents=True, exist_ok=True)
        conf_file = env_d / "10-deloway-lang.conf"
        content = f"# Generated by DeloWay Theme & System Engine\nLANGUAGE={lang_val}\n"
        atomic_write_if_changed(conf_file, content)
    except Exception as e:
        print(f"[deloway-theme] Note writing environment.d: {e}", file=sys.stderr)


# =============================================================================
# DeloWay unified toolkit theming (live dark/light switching)
# =============================================================================
#  GTK4 / libadwaita : ONE ~/.config/gtk-4.0/gtk.css holding BOTH palettes; dark lives
#                      under @media (prefers-color-scheme: dark), so running apps flip
#                      the instant the portal announces the new colour scheme.
#  GTK3              : two real themes (DeloWay-Dark / DeloWay-Light) = adw-gtk3 + our
#                      overrides. Switching gsettings gtk-theme reloads running apps.
#  Qt5 / Qt6         : QT_QPA_PLATFORMTHEME=gtk3 → Qt takes palette + fonts from the
#                      active DeloWay GTK theme (Qt6 follows changes live).
#  Fonts             : gsettings (interface/document/monospace) + a managed fontconfig
#                      file (rendering quality, Cairo for Arabic text).
# Strict monochrome: every "accent" slot is the neutral high-contrast colour.

DELOWAY_THEME_NAMES = {"dark": "DeloWay-Dark", "light": "DeloWay-Light", "glass": "DeloWay-Glass"}
# Written into everything generated for a "More themes" theme, so stale ones can be found
# and removed again without touching anything DeloWay did not create.
PACK_MARKER = "DeloWay More themes"


def data_home() -> Path:
    return Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local" / "share")


def gtk_theme_name(theme: dict) -> str:
    return DELOWAY_THEME_NAMES.get(theme["id"]) or f"DeloWay-{theme['id']}"


def kde_scheme_name(theme: dict) -> str:
    if theme["group"] == "builtin":
        return "DeloWay" + ("Dark" if theme["isDark"] else "Light")
    return f"DeloWay-{theme['id']}"


def prune_pack_outputs(config_home: Path, keep: set, dry_run: bool = False):
    """Remove generated files of pack themes that are no longer active (or the pack is off).
    Only DeloWay-made files are touched: theme dirs/schemes carry PACK_MARKER and the
    GTK4 stylesheets live in DeloWay's own themes/ folder."""
    builtin = set(deloway_themes.builtin_ids())
    targets = []
    troot = data_home() / "themes"
    if troot.is_dir():
        for d in troot.glob("DeloWay-*"):
            tid = d.name[len("DeloWay-"):]
            idx = d / "index.theme"
            if tid in keep or d.name in DELOWAY_THEME_NAMES.values() or not idx.is_file():
                continue
            if PACK_MARKER in idx.read_text(encoding="utf-8", errors="replace"):
                targets.append(d)
    for f in (config_home / "gtk-4.0" / "themes").glob("deloway-*.css"):
        tid = f.stem[len("deloway-"):]
        if tid not in keep and tid not in builtin:
            targets.append(f)
    for f in (data_home() / "color-schemes").glob("DeloWay-*.colors"):
        tid = f.stem[len("DeloWay-"):]
        if tid not in keep and PACK_MARKER in f.read_text(encoding="utf-8", errors="replace"):
            targets.append(f)
    for t in targets:
        if dry_run:
            print(f"[dry-run] Would remove {t}")
            continue
        backup.record(t)
        if t.is_dir():
            import shutil
            shutil.rmtree(t)
        else:
            t.unlink()
        print(f"[deloway-theme] Removed {t}")


def radius_tokens(element_radius: float) -> dict:
    """Mirror Theme.qml: 8px setting = 1.0; 4px ≈ sharp; 14px = rounded."""
    f = max(0.5, min(1.6, 1 + (element_radius - 8) / 12))
    return {"small": round(6 * f), "medium": round(10 * f), "large": round(14 * f)}


def _adw_vars(pal: dict) -> str:
    v = {
        "window-bg-color": pal["window_bg"], "window-fg-color": pal["window_fg"],
        "view-bg-color": pal["view_bg"], "view-fg-color": pal["view_fg"],
        "headerbar-bg-color": pal["headerbar_bg"], "headerbar-fg-color": pal["headerbar_fg"],
        "headerbar-border-color": pal["headerbar_border"], "headerbar-backdrop-color": pal["window_bg"],
        "headerbar-shade-color": pal["shade"],
        "sidebar-bg-color": pal["sidebar_bg"], "sidebar-fg-color": pal["sidebar_fg"],
        "sidebar-backdrop-color": pal["sidebar_bg"], "sidebar-border-color": pal["sidebar_border"],
        "sidebar-shade-color": pal["shade"],
        "secondary-sidebar-bg-color": pal["sidebar_bg"], "secondary-sidebar-fg-color": pal["sidebar_fg"],
        "secondary-sidebar-backdrop-color": pal["sidebar_bg"], "secondary-sidebar-border-color": pal["sidebar_border"],
        "card-bg-color": pal["card_bg"], "card-fg-color": pal["card_fg"], "card-shade-color": pal["shade"],
        "dialog-bg-color": pal["dialog_bg"], "dialog-fg-color": pal["window_fg"],
        "popover-bg-color": pal["popover_bg"], "popover-fg-color": pal["window_fg"], "popover-shade-color": pal["shade"],
        "thumbnail-bg-color": pal["card_bg"], "thumbnail-fg-color": pal["window_fg"],
        "shade-color": pal["shade"], "border-color": pal["border"],
        "accent-bg-color": pal["accent_bg"], "accent-fg-color": pal["accent_fg"], "accent-color": pal["accent"],
        "destructive-bg-color": pal["destructive"], "destructive-fg-color": "#ffffff", "destructive-color": pal["destructive"],
        "error-bg-color": pal["destructive"], "error-fg-color": "#ffffff", "error-color": pal["destructive"],
        "warning-bg-color": pal["warning"], "warning-fg-color": "rgba(0, 0, 0, 0.8)", "warning-color": pal["warning"],
        "success-bg-color": pal["success"], "success-fg-color": "#ffffff", "success-color": pal["success"],
    }
    return "\n".join(f"    --{k}: {val};" for k, val in v.items())


def build_gtk4_modular_theme(theme: dict) -> str:
    """Build modular GTK4 stylesheet for one expanded theme.
    Defines both standard @define-color tokens and CSS custom properties (--var)."""
    pal = theme["gtk"]
    theme_name = theme["id"]

    defines = [
        f"@define-color window_bg_color {pal['window_bg']};",
        f"@define-color window_fg_color {pal['window_fg']};",
        f"@define-color view_bg_color {pal['view_bg']};",
        f"@define-color view_fg_color {pal['view_fg']};",
        f"@define-color headerbar_bg_color {pal['headerbar_bg']};",
        f"@define-color headerbar_fg_color {pal['headerbar_fg']};",
        f"@define-color headerbar_border_color {pal['headerbar_border']};",
        f"@define-color headerbar_backdrop_color {pal['window_bg']};",
        f"@define-color headerbar_shade_color {pal['shade']};",
        f"@define-color sidebar_bg_color {pal['sidebar_bg']};",
        f"@define-color sidebar_fg_color {pal['sidebar_fg']};",
        f"@define-color sidebar_border_color {pal['sidebar_border']};",
        f"@define-color sidebar_shade_color {pal['shade']};",
        f"@define-color secondary_sidebar_bg_color {pal['sidebar_bg']};",
        f"@define-color secondary_sidebar_fg_color {pal['sidebar_fg']};",
        f"@define-color secondary_sidebar_border_color {pal['sidebar_border']};",
        f"@define-color card_bg_color {pal['card_bg']};",
        f"@define-color card_fg_color {pal['card_fg']};",
        f"@define-color dialog_bg_color {pal['dialog_bg']};",
        f"@define-color popover_bg_color {pal['popover_bg']};",
        f"@define-color popover_fg_color {pal['window_fg']};",
        f"@define-color border_color {pal['border']};",
        f"@define-color accent_bg_color {pal['accent_bg']};",
        f"@define-color accent_fg_color {pal['accent_fg']};",
        f"@define-color accent_color {pal['accent']};",
        f"@define-color destructive_bg_color {pal['destructive']};",
        f"@define-color destructive_fg_color #ffffff;",
        f"@define-color destructive_color {pal['destructive']};",
        f"@define-color error_bg_color {pal['destructive']};",
        f"@define-color error_fg_color #ffffff;",
        f"@define-color error_color {pal['destructive']};",
        f"@define-color warning_bg_color {pal['warning']};",
        f"@define-color warning_fg_color {'rgba(0, 0, 0, 0.8)' if theme['isDark'] else '#000000'};",
        f"@define-color warning_color {pal['warning']};",
        f"@define-color success_bg_color {pal['success']};",
        f"@define-color success_fg_color #ffffff;",
        f"@define-color success_color {pal['success']};",
    ]

    root_vars = _adw_vars(pal)

    return f"""/* ========================================================================== */
/* DeloWay GTK4 Theme Palette: {theme_name.upper():<10}                           */
/* {"Strict Monochrome — Generated by deloway-theme-apply.py                     " if theme["group"] == "builtin" else (theme["name"]["en"] + " (More themes) — Generated by deloway-theme-apply.py").ljust(76)} */
/* ========================================================================== */

/* --- Standard GTK @define-color definitions --- */
{chr(10).join(defines)}

/* --- Libadwaita CSS custom properties --- */
:root {{
{root_vars}
}}
"""


def build_nautilus_css(radius: dict) -> str:
    """Build dedicated, comprehensive Nautilus (GNOME Files) stylesheet.
    Customizes window, sidebar, pathbar breadcrumbs, navigation, file views,
    floating status pill, search bar, popovers, and scrollbars matching DeloWay."""
    r_small = radius["small"]
    r_med = radius["medium"]

    return f"""/* ========================================================================== */
/* DeloWay Nautilus (GNOME Files) Deep Theming                                */
/* Scoped to Nautilus to ensure 100% monochrome consistency & GTK safety.     */
/* ========================================================================== */

/* --- Main Window & Container --- */
window.nautilus-window,
.nautilus-window {{
    background-color: @window_bg_color;
    color: @window_fg_color;
}}

/* Transparent intermediate containers so window / glass background shows through */
.nautilus-window notebook,
.nautilus-window notebook stack,
.nautilus-window paned,
.nautilus-window .view,
.nautilus-window gridview,
.nautilus-window columnview,
.nautilus-window listview {{
    background-color: transparent;
    color: @view_fg_color;
}}

/* Paned Separator */
.nautilus-window paned > separator,
.nautilus-window separator {{
    background-color: @sidebar_border_color;
    min-width: 1px;
    min-height: 1px;
}}

/* --- Sidebar Styling --- */
.nautilus-window .navigation-sidebar,
.nautilus-window scrolledwindow.sidebar,
.nautilus-window .places-view {{
    background-color: @sidebar_bg_color;
    color: @sidebar_fg_color;
}}

/* Directional sidebar borders (RTL and LTR) */
.nautilus-window:dir(ltr) .navigation-sidebar {{
    border-right: 1px solid @sidebar_border_color;
    border-left: none;
}}
.nautilus-window:dir(rtl) .navigation-sidebar {{
    border-left: 1px solid @sidebar_border_color;
    border-right: none;
}}

/* Sidebar rows */
.nautilus-window .navigation-sidebar > row,
.nautilus-window .navigation-sidebar listview row,
.nautilus-window .places-view row,
.nautilus-window .navigation-sidebar row {{
    min-height: 34px;
    margin: 2px 6px;
    padding: 4px 10px;
    border-radius: {r_small}px;
    border: 1px solid transparent;
    transition: background-color 150ms ease, color 150ms ease;
}}

.nautilus-window .navigation-sidebar > row:hover,
.nautilus-window .navigation-sidebar listview row:hover,
.nautilus-window .places-view row:hover,
.nautilus-window .navigation-sidebar row:hover {{
    background-color: alpha(currentColor, 0.08);
    border-color: transparent;
}}

.nautilus-window .navigation-sidebar > row:selected,
.nautilus-window .navigation-sidebar listview row:selected,
.nautilus-window .places-view row:selected,
.nautilus-window .navigation-sidebar row:selected {{
    background-color: alpha(currentColor, 0.16);
    color: @window_fg_color;
    border: 1px solid alpha(currentColor, 0.30);
    border-radius: {r_small}px;
    font-weight: 600;
}}

/* --- Headerbar & Navigation Buttons --- */
.nautilus-window headerbar {{
    background-color: @headerbar_bg_color;
    border-bottom: 1px solid @headerbar_border_color;
    color: @headerbar_fg_color;
    min-height: 48px;
    padding: 0 8px;
}}

.nautilus-window headerbar button {{
    border-radius: {r_small}px;
    min-width: 32px;
    min-height: 32px;
    padding: 4px 8px;
    color: @headerbar_fg_color;
    background-color: transparent;
    border: 1px solid transparent;
    transition: background-color 150ms ease, border-color 150ms ease;
}}

.nautilus-window headerbar button:hover {{
    background-color: alpha(currentColor, 0.08);
    border-color: alpha(currentColor, 0.12);
}}

.nautilus-window headerbar button:checked,
.nautilus-window headerbar button:active {{
    background-color: alpha(currentColor, 0.16);
    border-color: alpha(currentColor, 0.25);
    color: @headerbar_fg_color;
}}

/* --- Path Bar / Breadcrumbs --- */
.nautilus-window .path-bar,
.nautilus-window nautilus-path-bar,
.nautilus-window .path-buttons-box {{
    margin: 0 4px;
}}

.nautilus-window .path-bar button,
.nautilus-window button.path-button,
.nautilus-window .path-buttons-box button {{
    border-radius: {r_small}px;
    padding: 4px 10px;
    font-weight: 500;
    color: @headerbar_fg_color;
    background-color: transparent;
    border: 1px solid transparent;
    margin: 0 1px;
    transition: background-color 150ms ease;
}}

.nautilus-window .path-bar button:hover,
.nautilus-window button.path-button:hover,
.nautilus-window .path-buttons-box button:hover {{
    background-color: alpha(currentColor, 0.08);
    border-color: alpha(currentColor, 0.12);
}}

.nautilus-window .path-bar button:checked,
.nautilus-window button.path-button:checked,
.nautilus-window button.path-button.current-dir,
.nautilus-window .path-buttons-box button:checked {{
    background-color: alpha(currentColor, 0.16);
    color: @headerbar_fg_color;
    font-weight: 700;
    border-color: alpha(currentColor, 0.25);
}}

.nautilus-window .location-bar entry,
.nautilus-window .path-bar entry {{
    background-color: @card_bg_color;
    border: 1px solid @border_color;
    border-radius: {r_small}px;
    color: @window_fg_color;
    padding: 5px 10px;
}}

/* --- Search Bar --- */
.nautilus-window searchbar,
.nautilus-window searchbar > revealer > box {{
    background-color: @headerbar_bg_color;
    border-bottom: 1px solid @headerbar_border_color;
    padding: 6px 10px;
}}

.nautilus-window searchbar entry {{
    background-color: @card_bg_color;
    border: 1px solid @border_color;
    border-radius: {r_small}px;
    color: @window_fg_color;
    padding: 6px 12px;
}}

.nautilus-window searchbar entry:focus-within {{
    border-color: @accent_bg_color;
    outline: none;
}}

/* --- File Views (Grid View / Card Style & Column/List View) --- */
.nautilus-window gridview > child,
.nautilus-window gridview item,
.nautilus-window .view.grid-view item {{
    border-radius: {r_small}px;
    padding: 8px;
    margin: 4px;
    border: 1px solid transparent;
    transition: background-color 150ms ease, border-color 150ms ease;
}}

.nautilus-window gridview > child:hover,
.nautilus-window gridview item:hover,
.nautilus-window .view.grid-view item:hover {{
    background-color: alpha(currentColor, 0.08);
    border-color: transparent;
}}

.nautilus-window gridview > child:selected,
.nautilus-window gridview > child:selected:focus,
.nautilus-window gridview item:selected,
.nautilus-window .view.grid-view item:selected {{
    background-color: alpha(currentColor, 0.18);
    border: 1px solid alpha(currentColor, 0.35);
    border-radius: {r_small}px;
    color: @view_fg_color;
    outline: none;
}}

.nautilus-window columnview row,
.nautilus-window listview row {{
    min-height: 36px;
    padding: 4px 8px;
    margin: 1px 4px;
    border-radius: {r_small}px;
    border: 1px solid transparent;
    transition: background-color 150ms ease, border-color 150ms ease;
}}

.nautilus-window columnview row:hover,
.nautilus-window listview row:hover {{
    background-color: alpha(currentColor, 0.08);
    border-color: transparent;
}}

.nautilus-window columnview row:selected,
.nautilus-window columnview row:selected:focus,
.nautilus-window listview row:selected {{
    background-color: alpha(currentColor, 0.18);
    border: 1px solid alpha(currentColor, 0.35);
    border-radius: {r_small}px;
    color: @view_fg_color;
    outline: none;
}}

.nautilus-window columnview header button,
.nautilus-window columnview header {{
    background-color: @headerbar_bg_color;
    border-bottom: 1px solid @border_color;
    color: alpha(currentColor, 0.70);
    font-weight: 600;
    padding: 6px 10px;
    border-top: none;
    border-left: none;
    border-right: none;
}}

.nautilus-window columnview header button:hover {{
    color: @view_fg_color;
    background-color: alpha(currentColor, 0.08);
}}

/* Rubberband selection */
.nautilus-window rubberband,
.nautilus-window .rubberband {{
    background-color: alpha(currentColor, 0.12);
    border: 1px solid alpha(currentColor, 0.40);
    border-radius: 4px;
}}

/* --- Floating Status Bar (Pill) --- */
.nautilus-window .floating-bar,
.nautilus-window nautilus-floating-bar,
.nautilus-floating-bar {{
    background-color: @popover_bg_color;
    color: @popover_fg_color;
    border: 1px solid @border_color;
    border-radius: 9999px;
    padding: 5px 14px;
    margin: 12px;
    box-shadow: 0 4px 16px rgba(0, 0, 0, 0.40);
    font-size: 12px;
}}

/* --- Popovers & Context Menus --- */
.nautilus-window popover > contents,
.nautilus-window popover.menu > contents {{
    background-color: @popover_bg_color;
    color: @popover_fg_color;
    border: 1px solid @border_color;
    border-radius: {r_med}px;
    padding: 6px;
    box-shadow: 0 8px 24px rgba(0, 0, 0, 0.60);
}}

.nautilus-window popover modelbutton,
.nautilus-window popover listview row,
.nautilus-window popover button {{
    min-height: 30px;
    padding: 5px 12px;
    border-radius: {r_small}px;
    color: @popover_fg_color;
    border: 1px solid transparent;
}}

.nautilus-window popover modelbutton:hover,
.nautilus-window popover modelbutton:selected,
.nautilus-window popover listview row:hover,
.nautilus-window popover listview row:selected,
.nautilus-window popover button:hover {{
    background-color: alpha(currentColor, 0.12);
    color: @popover_fg_color;
}}

.nautilus-window popover separator {{
    background-color: @border_color;
    min-height: 1px;
    margin: 4px 6px;
}}

/* --- Scrollbars --- */
.nautilus-window scrollbar {{
    background-color: transparent;
}}

.nautilus-window scrollbar slider {{
    min-width: 6px;
    min-height: 6px;
    border-radius: 6px;
    background-color: alpha(currentColor, 0.25);
    transition: all 150ms ease;
}}

.nautilus-window scrollbar slider:hover {{
    min-width: 9px;
    min-height: 9px;
    background-color: alpha(currentColor, 0.50);
}}

/* --- Progress / Operations --- */
.nautilus-window progressbar trough {{
    background-color: alpha(currentColor, 0.12);
    border-radius: 4px;
}}

.nautilus-window progressbar progress {{
    background-color: @accent_bg_color;
    border-radius: 4px;
}}
"""


def write_gtk4_modular_themes(gtk4_dir: Path, radius: dict, themes: list, dry_run: bool = False):
    """Write modular GTK4 stylesheets (deloway-<id>.css for every generated theme, nautilus.css)
    into ~/.config/gtk-4.0/themes/."""
    themes_dir = gtk4_dir / "themes"
    if not dry_run:
        themes_dir.mkdir(parents=True, exist_ok=True)

    for theme in themes:
        content = build_gtk4_modular_theme(theme)
        atomic_write_if_changed(themes_dir / f"deloway-{theme['id']}.css", content, dry_run=dry_run)

    nautilus_content = build_nautilus_css(radius)
    atomic_write_if_changed(themes_dir / "nautilus.css", nautilus_content, dry_run=dry_run)


TARGET_LINE_SPACING = 1.5   # same as Theme.multilineHeight in the shell


def gtk_line_height(font_family: str) -> float:
    """Pango line-height factor that brings `font_family` to 1.5x its size. Cairo and Noto
    Kufi Arabic space lines at ~1.9x, which spreads wrapped labels (Nautilus file names,
    dialogs) apart; fonts already under 1.5x get 1.0 (unchanged)."""
    try:
        import gi
        gi.require_version("Pango", "1.0")
        gi.require_version("PangoCairo", "1.0")
        from gi.repository import Pango, PangoCairo
        ctx = PangoCairo.FontMap.get_default().create_context()
        metrics = ctx.get_metrics(Pango.FontDescription.from_string(f"{font_family} 100px"), None)
        natural = metrics.get_height() / Pango.SCALE / 100
    except (ImportError, ValueError, AttributeError):
        natural = 1.88 if font_family == "Cairo" else 1.0
    return round(min(1.0, TARGET_LINE_SPACING / natural), 2) if natural > 0 else 1.0


def build_gtk4_css(radius: dict, theme_name: str = "dark", font_family: str = "Cairo") -> str:
    """DeloWay GTK4 / libadwaita root stylesheet.
    Imports active modular theme palette and dedicated Nautilus styling."""
    r = radius
    target_theme = theme_name if deloway_themes.theme_path(theme_name) else deloway_themes.default_theme()

    return f"""/* ========================================================================== */
/* DeloWay GTK4 / Libadwaita Stylesheet — Dynamic Theme Loader                 */
/* Mode: {target_theme:<10} Identity: {"Strict Monochrome (OLED / Light / Glass)" if target_theme in deloway_themes.builtin_ids() else "More themes"} */
/* ========================================================================== */

@import url("themes/deloway-{target_theme}.css");
@import url("themes/nautilus.css");

/* --- Global Shape Language (Settings → Appearance → Shell Corner Radius) --- */
button, entry, spinbutton, dropdown > button, combobox > box > button,
switch, .linked > button, searchbar entry {{ border-radius: {r["small"]}px; }}
switch > slider {{ border-radius: {max(r["small"] - 2, 2)}px; }}
.card, list.boxed-list, .boxed-list, row.expander, preferencesgroup .boxed-list,
listview.card, .navigation-sidebar > row, popover > contents,
popover.menu > contents, toast, .osd {{ border-radius: {r["medium"]}px; }}
window.dialog, dialog-host > dialog > sheet, .dialog-sheet, window.messagedialog,
floating-sheet > sheet, bottom-sheet > sheet {{ border-radius: {r["large"]}px; }}

/* Global Selection & Focus */
selection {{ background-color: alpha(currentColor, 0.18); }}
*:focus-visible {{ outline-color: alpha(currentColor, 0.55); }}
""" + (f"""
/* Line spacing for {font_family}: 1.5x its size instead of its own ~1.9x (GTK4 only; GTK3
   has no line-height). Wrapped labels stop drifting apart; diacritics still fit. */
label {{ line-height: {lh}; }}
""" if (lh := gtk_line_height(font_family)) < 1.0 else "")


def build_gtk3_theme(theme: dict, radius: dict, base_url: str) -> str:
    """GTK3 theme CSS: adw-gtk3 (or GTK's own Adwaita) + DeloWay overrides + shape tokens."""
    r = radius
    return (f'@import url("{base_url}");\n\n'
            + build_gtk_css(theme)
            + f"""
/* --- Shape language (Settings → Appearance → Shell Corner Radius) --- */
button, entry, spinbutton, combobox button, .linked > button {{ border-radius: {r["small"]}px; }}
.linked > button:not(:first-child):not(:last-child) {{ border-radius: 0; }}
popover, popover.background, menu, .menu, .context-menu, tooltip.background {{ border-radius: {r["medium"]}px; }}
window.csd.dialog, messagedialog.csd {{ border-radius: {r["large"]}px; }}
""")


def write_gtk3_themes(radius: dict, themes: list, dry_run: bool = False):
    """Install ~/.local/share/themes/DeloWay-<name> (index.theme + gtk-3.0) for every generated theme."""
    themes_root = data_home() / "themes"
    for theme in themes:
        mode, name = theme["mode"], gtk_theme_name(theme)
        # Base: adw-gtk3 (adw-gtk-theme) when installed, else the Adwaita GTK3 compiles in.
        # There is no /usr/share/themes/Adwaita-dark/gtk-3.0/gtk.css file to import — that
        # path made GTK3 apps render the DeloWay overrides with no base theme at all.
        adw = Path("/usr/share/themes") / ("adw-gtk3-dark" if mode in ("dark", "glass") else "adw-gtk3") / "gtk-3.0" / "gtk.css"
        if adw.is_file():
            base_url, base_name = f"file://{adw}", adw.parent.parent.name
        else:
            base_url = ("resource:///org/gtk/libgtk/theme/Adwaita/"
                        + ("gtk-contained-dark.css" if mode in ("dark", "glass") else "gtk-contained.css"))
            base_name = "Adwaita"
        tdir = themes_root / name
        what = "strict monochrome" if theme["group"] == "builtin" else f"{theme['name']['en']} ({PACK_MARKER})"
        index = (f"[Desktop Entry]\nType=X-GNOME-Metatheme\nName={name}\n"
                 f"Comment=DeloWay {what} ({mode}) on top of {base_name}\n"
                 f"Encoding=UTF-8\n\n[X-GNOME-Metatheme]\nGtkTheme={name}\n")
        if not dry_run:
            (tdir / "gtk-3.0").mkdir(parents=True, exist_ok=True)
        atomic_write_if_changed(tdir / "index.theme", index, dry_run=dry_run)
        atomic_write_if_changed(tdir / "gtk-3.0" / "gtk.css", build_gtk3_theme(theme, radius, base_url), dry_run=dry_run)


GTK3_USER_CSS = """/* DeloWay: GTK3 styling lives in the DeloWay-Dark / DeloWay-Light themes
   (~/.local/share/themes). This user stylesheet is intentionally mode-agnostic:
   GTK3 loads it only once at startup, so mode-specific colours here would stick
   after a live dark/light switch. */
"""


# Terminal fonts: DeloWay's kitty profile uses this family (config/kitty/kitty.conf).
TERMINAL_FONT = "JetBrainsMono Nerd Font"
# Monospace face with Arabic glyphs (ttf-dejavu): what a terminal falls back to for Arabic.
TERMINAL_ARABIC_FALLBACK = "DejaVu Sans Mono"


def write_fontconfig(font_family: str = "Cairo", dry_run: bool = False):
    """Managed fontconfig.

    - The desktop UI typeface (Cairo, SF Pro, etc.) is used for system-ui and desktop apps,
      while generic web families (sans-serif, serif) preserve standard, proportional web
      typography (Inter, Noto Sans, Noto Sans Arabic UI) with correct line heights so web
      browsers and third-party apps never suffer from oversized or broken line metrics.
    - Terminals are exempt: monospace requests never resolve to it. A terminal font
      without Arabic glyphs falls back to a monospace face that has them, instead of
      fontconfig's default sans-serif fallback.
    """
    ui = font_family.replace("&", "&amp;").replace("<", "&lt;")
    extra_prefer = ""
    if font_family == "SF Pro":
        extra_prefer = "<family>SF Arabic</family>"
    elif font_family == "SF Arabic":
        extra_prefer = "<family>SF Pro</family>"

    conf = f"""<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
<!-- Managed by DeloWay (deloway-theme-apply.py). -->
<fontconfig>
  <!-- Legibility: grayscale AA (no colour fringes on OLED), slight hinting -->
  <match target="font">
    <edit name="antialias" mode="assign"><bool>true</bool></edit>
    <edit name="hinting" mode="assign"><bool>true</bool></edit>
    <edit name="hintstyle" mode="assign"><const>hintslight</const></edit>
    <edit name="rgba" mode="assign"><const>none</const></edit>
    <edit name="lcdfilter" mode="assign"><const>lcddefault</const></edit>
    <edit name="embeddedbitmap" mode="assign"><bool>false</bool></edit>
  </match>

  <!-- System-UI: matches chosen desktop UI typeface for OS interface elements -->
  <alias>
    <family>system-ui</family>
    <prefer>
      <family>{ui}</family>
      {extra_prefer}
      <family>Inter</family>
      <family>Noto Sans Arabic UI</family>
      <family>DejaVu Sans</family>
    </prefer>
  </alias>

  <!-- Generic sans-serif: Modern clean web typography (Inter + Noto Sans Arabic UI) -->
  <alias>
    <family>sans-serif</family>
    <prefer>
      <family>Inter</family>
      <family>Noto Sans</family>
      <family>Noto Sans Arabic UI</family>
      <family>Noto Sans Arabic</family>
      <family>DejaVu Sans</family>
    </prefer>
  </alias>

  <!-- Generic serif: True Serif fonts with Arabic Naskh fallback -->
  <alias>
    <family>serif</family>
    <prefer>
      <family>DejaVu Serif</family>
      <family>Noto Serif</family>
      <family>Noto Naskh Arabic</family>
    </prefer>
  </alias>

  <!-- Pair Apple's SF Pro and SF Arabic bidirectionally for seamless multilingual typography -->
  <match target="pattern">
    <test name="family"><string>SF Pro</string></test>
    <edit name="family" mode="append"><string>SF Arabic</string></edit>
  </match>
  <match target="pattern">
    <test name="family"><string>SF Arabic</string></test>
    <edit name="family" mode="append"><string>SF Pro</string></edit>
  </match>

  <!-- Terminals keep their monospace font. Characters it lacks (Arabic) come from a
       monospace face placed right after it, ahead of the sans-serif fallback. -->
  <match target="pattern">
    <test name="family"><string>monospace</string></test>
    <edit name="family" mode="append" binding="strong"><string>{TERMINAL_ARABIC_FALLBACK}</string></edit>
  </match>
  <match target="pattern">
    <test name="family"><string>{TERMINAL_FONT}</string></test>
    <edit name="family" mode="append" binding="strong"><string>{TERMINAL_ARABIC_FALLBACK}</string></edit>
  </match>
</fontconfig>
"""
    target = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "fontconfig" / "conf.d" / "60-deloway.conf"
    if not dry_run:
        target.parent.mkdir(parents=True, exist_ok=True)
    return atomic_write_if_changed(target, conf, dry_run=dry_run)



QT_ENV = {"QT_QPA_PLATFORMTHEME": "gtk3"}


def qt_environment() -> dict:
    """The Qt variables for the session: the gtk3 platform theme, and the Breeze style
    when installed — KDE apps started on their own (Ark, Okular…) ignore kdeglobals'
    widgetStyle and fell back to the flat Fusion style."""
    env = dict(QT_ENV)
    if breeze_style_installed():
        env["QT_STYLE_OVERRIDE"] = "Breeze"
    return env


# KDE apps (Dolphin, Kate, Okular…) take colours, icons and fonts from ~/.config/kdeglobals,
# not from the Qt platform theme: without it they fell back to Breeze — blue selection,
# blue folders — whatever GTK and qt6ct said. Same monochrome palette as the GTK themes.
KDE_MANAGED_HEADER = "# Colours, icons and fonts below are managed by DeloWay (scripts/deloway-theme-apply.py)"


def _kde_rgb(hex_color: str) -> str:
    h = hex_color.lstrip("#")
    return ",".join(str(int(h[i:i + 2], 16)) for i in (0, 2, 4))


def breeze_style_installed() -> bool:
    return any(Path(d, "styles", "breeze6.so").exists()
               for d in ("/usr/lib/qt6/plugins", "/usr/lib64/qt6/plugins"))


def build_kdeglobals_groups(theme: dict, font_family: str, font_scale: float, icon_theme: str) -> dict:
    k = theme["kde"]
    muted, alt, button, tooltip = k["muted"], k["alt"], k["button"], k["tooltip"]
    # Selection: the identity's active colour (white on black / slate on white), as the GTK
    # themes use it. Breeze fills progress bars, sliders and checked boxes with it: the
    # dark grey used before (#2e2e2e) left a copy's progress nearly invisible.
    # In an inactive window the places panel keeps the selected row filled but draws its
    # name in the normal text colour (KFilePlacesView), so white there was white on white:
    # inactive windows get their own mid-grey selection ([Colors:Selection][Inactive]),
    # readable under the normal text and still visible as a fill.
    selection = k["selection"]
    selection_inactive = k["selectionInactive"]
    scheme = kde_scheme_name(theme)

    def role(bg, fg, bg_alt=None):
        return {
            "BackgroundNormal": _kde_rgb(bg), "BackgroundAlternate": _kde_rgb(bg_alt or bg),
            "ForegroundNormal": _kde_rgb(fg), "ForegroundInactive": _kde_rgb(muted),
            "ForegroundActive": _kde_rgb(fg), "ForegroundLink": _kde_rgb(fg),
            "ForegroundVisited": _kde_rgb(muted),
            # Focus rings and hover: the neutral high-contrast colour, never an accent.
            "DecorationFocus": _kde_rgb(selection), "DecorationHover": _kde_rgb(muted),
            # The only three semantic colours.
            "ForegroundNegative": _kde_rgb(k["danger"]),
            "ForegroundNeutral": _kde_rgb(k["warning"]),
            "ForegroundPositive": _kde_rgb(k["success"]),
        }

    size = max(6, round(11 * font_scale))
    groups = {
        "General": {
            "ColorScheme": scheme,
            "font": f"{font_family},{size},-1,5,400,0,0,0,0,0,0,0,0,0,0,1",
            "menuFont": f"{font_family},{size},-1,5,400,0,0,0,0,0,0,0,0,0,0,1",
            "toolBarFont": f"{font_family},{max(6, size - 1)},-1,5,400,0,0,0,0,0,0,0,0,0,0,1",
            "smallestReadableFont": f"{font_family},{max(6, size - 2)},-1,5,400,0,0,0,0,0,0,0,0,0,0,1",
            "fixed": f"{TERMINAL_FONT},{size},-1,5,400,0,0,0,0,0,0,0,0,0,0,1",
        },
        "Icons": {"Theme": icon_theme},
        # Breeze draws KDE apps as designed (rounded selection, framed location bar) and
        # takes every colour from the scheme; Fusion (square, flat) only when it is missing.
        "KDE": {"widgetStyle": "Breeze" if breeze_style_installed() else "Fusion"},
        # KDE apps with a colour-scheme menu (Dolphin, Kate, Okular…) read the scheme from
        # their own rc, falling back to kdeglobals; unset, they picked Breeze (Dark)
        # themselves on a non-Plasma desktop. Set once here for all of them.
        "UiSettings": {"ColorScheme": scheme},
        # Window (sidebars, status bar, dialogs) one step above View (the file list, text
        # areas), as the GTK themes layer sidebar_bg over view_bg: with both pure black
        # Dolphin's places panel, toolbar and files ran together as one flat surface.
        "Colors:Window": role(k["windowBg"], k["fg"], alt),
        "Colors:View": role(k["viewBg"], k["fg"], alt),
        "Colors:Button": role(button, k["fg"]),
        "Colors:Header": role(k["headerBg"], k["fg"]),
        "Colors:Tooltip": role(tooltip, k["fg"]),
        "Colors:Complementary": role(k["complementaryBg"], k["fg"]),
        "Colors:Selection": role(selection, k["selectionFg"]),
        "Colors:Selection][Inactive": role(selection_inactive, k["fg"]),
        "WM": {
            "activeBackground": _kde_rgb(k["headerBg"]), "activeForeground": _kde_rgb(k["fg"]),
            "inactiveBackground": _kde_rgb(k["headerBg"]), "inactiveForeground": _kde_rgb(muted),
        },
        # No tinting of inactive windows: it shifted the monochrome palette.
        "ColorEffects:Inactive": {"Enable": "false", "ChangeSelectionColor": "false"},
    }
    return groups


COLOR_GROUPS = ("Colors:Window", "Colors:View", "Colors:Button", "Colors:Header", "Colors:Tooltip",
                "Colors:Complementary", "Colors:Selection", "Colors:Selection][Inactive", "WM",
                "ColorEffects:Inactive")


def write_kde_color_schemes(data_home: Path, themes: list, dry_run: bool = False):
    """~/.local/share/color-schemes/<scheme>.colors for every generated theme (DeloWayDark,
    DeloWayLight, DeloWay-<pack id>). KDE apps resolve the ColorScheme named in kdeglobals
    to one of these files; a name with no file made them fall back to Breeze (Dark)."""
    seen = set()
    for theme in themes:
        groups = build_kdeglobals_groups(theme, "Cairo", 1.0, "")
        name = groups["General"]["ColorScheme"]
        if name in seen:
            continue                          # Glass shares DeloWayDark
        seen.add(name)
        title = ("DeloWay " + ("Dark" if theme["isDark"] else "Light")) if theme["group"] == "builtin" \
            else f"DeloWay {theme['name']['en']}"
        lines = ["[General]", f"ColorScheme={name}", f"Name={title}", ""]
        if theme["group"] != "builtin":
            lines.insert(0, f"# {PACK_MARKER}")
        for group in COLOR_GROUPS:
            lines.append(f"[{group}]")
            lines.extend(f"{k}={v}" for k, v in groups[group].items())
            lines.append("")
        if not dry_run:
            (data_home / "color-schemes").mkdir(parents=True, exist_ok=True)
        atomic_write_if_changed(data_home / "color-schemes" / f"{name}.colors", "\n".join(lines), dry_run=dry_run)


def write_kdeglobals(theme: dict, font_family: str, font_scale: float, icon_theme: str,
                     config_home: Path, dry_run: bool = False) -> bool:
    """Merge DeloWay's groups into kdeglobals: our keys are set, anything else the user
    (or another KDE app) keeps there is left as it is."""
    import configparser
    target = config_home / "kdeglobals"
    cfg = configparser.RawConfigParser(strict=False, delimiters=("=",), comment_prefixes=("#",))
    cfg.optionxform = str   # KConfig keys are case-sensitive
    if target.exists():
        try:
            cfg.read(target, encoding="utf-8")
        except configparser.Error as e:
            print(f"[deloway-theme] kdeglobals unreadable, left alone: {e}", file=sys.stderr)
            return False
    for group, keys in build_kdeglobals_groups(theme, font_family, font_scale, icon_theme).items():
        if not cfg.has_section(group):
            cfg.add_section(group)
        for k, v in keys.items():
            cfg.set(group, k, v)
    lines = [KDE_MANAGED_HEADER, ""]
    for group in cfg.sections():
        lines.append(f"[{group}]")
        lines.extend(f"{k}={v}" for k, v in cfg.items(group))
        lines.append("")
    return atomic_write_if_changed(target, "\n".join(lines), dry_run=dry_run)


# Dolphin's side panels live in QMainWindow dock areas, which Qt places physically: in an
# Arabic UI the places panel stayed on the left while everything else read right to
# left. On a language switch the saved layout (~/.local/state/dolphinstaterc) is mirrored
# — left and right dock areas swap, every other choice (sizes, hidden panels, toolbars)
# is kept — and the side it was mirrored for is remembered, so it happens once.
DOCK_STATE_MARKER, DOCK_SEQUENCE, DOCK_WIDGET, DOCK_TABBED = 0xfd, 0xfc, 0xfb, 0xfa


def _dock_area_offsets(blob: bytes) -> list:
    """Offsets of each dock area's position int in a QMainWindow::saveState() blob."""
    import struct
    p = 0

    def u8():
        nonlocal p
        p += 1
        return blob[p - 1]

    def i32():
        nonlocal p
        p += 4
        return struct.unpack_from(">i", blob, p - 4)[0]

    def skip_string():
        nonlocal p
        n = struct.unpack_from(">I", blob, p)[0]
        p += 4 + (0 if n == 0xFFFFFFFF else n)

    def area_info():
        marker = u8()
        if marker == DOCK_TABBED:
            i32()
        elif marker != DOCK_SEQUENCE:
            raise ValueError("unexpected dock layout marker")
        u8()                                   # orientation
        for _ in range(i32()):
            item = u8()
            if item == DOCK_WIDGET:
                skip_string()                  # object name
                u8()                           # flags
                for _ in range(4):
                    i32()                      # pos/size (or floating geometry)
            elif item == DOCK_SEQUENCE:
                for _ in range(4):
                    i32()
                area_info()
            else:
                raise ValueError("unexpected dock item marker")

    if i32() != 0xFF:
        raise ValueError("not a QMainWindow state")
    i32()                                      # version
    if u8() != DOCK_STATE_MARKER:
        raise ValueError("no dock areas")
    offsets = []
    for _ in range(i32()):
        offsets.append(p)
        i32()                                  # position: 0 left, 1 right, 2 top, 3 bottom
        i32()
        i32()                                  # area size
        area_info()
    return offsets


def mirror_dock_areas(blob: bytes) -> bytes:
    import struct
    out = bytearray(blob)
    for off in _dock_area_offsets(blob):
        pos = struct.unpack_from(">i", blob, off)[0]
        if pos in (0, 1):
            struct.pack_into(">i", out, off, 1 - pos)
    return bytes(out)


def dolphin_window_open() -> bool:
    try:
        out = subprocess.run(["hyprctl", "clients", "-j"], capture_output=True, text=True, timeout=3).stdout
        return any(c.get("class") == "org.kde.dolphin" for c in json.loads(out or "[]"))
    except (OSError, ValueError, subprocess.SubprocessError):
        return True   # cannot tell: leave the layout alone this time


def sync_dolphin_panel_side(ui_language: str, dry_run: bool = False) -> bool:
    import base64
    import configparser
    state_home = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local" / "state")
    target = state_home / "dolphinstaterc"
    want = "right" if ui_language == "ar" else "left"
    if not target.exists():
        return False                            # no saved layout yet: next time
    cfg = configparser.RawConfigParser(strict=False, delimiters=("=",), comment_prefixes=("#",))
    cfg.optionxform = str
    try:
        cfg.read(target, encoding="utf-8")
    except configparser.Error:
        return False
    side = cfg.get("DeloWay", "PlacesPanelSide", fallback="left")   # Dolphin's own default
    if side == want or not cfg.has_option("State", "State"):
        return False
    # An open window writes its layout back when it closes, over ours.
    if dolphin_window_open():
        return False
    try:
        blob = base64.b64decode(cfg.get("State", "State"))
        mirrored = base64.b64encode(mirror_dock_areas(blob)).decode("ascii")
    except (ValueError, IndexError):
        return False                            # unknown layout format: leave it
    cfg.set("State", "State", mirrored)
    if not cfg.has_section("DeloWay"):
        cfg.add_section("DeloWay")
    cfg.set("DeloWay", "PlacesPanelSide", want)
    lines = []
    for group in cfg.sections():
        lines.append(f"[{group}]")
        lines.extend(f"{k}={v}" for k, v in cfg.items(group))
        lines.append("")
    return atomic_write_if_changed(target, "\n".join(lines), dry_run=dry_run)


def apply_qt_environment(dry_run: bool = False):
    """Qt5/Qt6 → gtk3 platform theme (palette + fonts from the DeloWay GTK theme).
    Persisted for new sessions (environment.d) and pushed into the running one."""
    env_file = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "environment.d" / "80-deloway-toolkits.conf"
    qt_env = qt_environment()
    body = "# Managed by DeloWay: Qt apps take palette/fonts from the DeloWay GTK theme\n" + \
           "".join(f"{k}={v}\n" for k, v in qt_env.items())
    if not dry_run:
        env_file.parent.mkdir(parents=True, exist_ok=True)
    atomic_write_if_changed(env_file, body, dry_run=dry_run)
    if dry_run:
        return
    for k, v in qt_env.items():
        deloway_hypr.keyword("env", f"{k},{v}")
    subprocess.run(["dbus-update-activation-environment", "--systemd"] + [f"{k}={v}" for k, v in qt_env.items()],
                   capture_output=True, timeout=5)


def configure_flatpak_theming(dry_run: bool = False):
    """Flatpak apps built on libadwaita (GNOME Calendar…) cannot see ~/.config/gtk-4.0 and
    drew Adwaita: dark grey, blue accent. A user-wide, read-only override lets every one of
    them load the DeloWay stylesheet (self-contained, no imports; it follows the colour
    scheme the portal reports, so they switch with the shell). Set once; nothing else in
    the user's Flatpak overrides is touched. GTK3 Flatpaks are not covered: our GTK3
    themes import adw-gtk3 from /usr/share, which a Flatpak does not have."""
    grant = "xdg-config/gtk-4.0:ro"
    if not dry_run:
        fp = data_home() / "flatpak"
        # Even `flatpak override --show` creates the user installation's bookkeeping files;
        # back up the folder only when it does not exist yet (it can hold app installations).
        for path in ((fp,) if not fp.exists() else (fp / "overrides" / "global", fp / ".changed")):
            backup.record(path)
    try:
        shown = subprocess.run(["flatpak", "override", "--user", "--show"], capture_output=True,
                               text=True, timeout=5).stdout
    except (OSError, subprocess.SubprocessError):
        return                                    # no Flatpak on this system
    if grant in shown:
        return
    if dry_run:
        print(f"[dry-run] flatpak override --user --filesystem={grant}")
        return
    subprocess.run(["flatpak", "override", "--user", f"--filesystem={grant}"], capture_output=True, timeout=10)
    print(f"[deloway-theme] Flatpak apps may read the DeloWay GTK4 stylesheet ({grant})")


def set_gsettings_raw(schema: str, key: str, val: str, dry_run: bool = False):
    """Set any schema/key (skips missing keys on older GNOME schemas)."""
    try:
        cur = subprocess.run(["gsettings", "get", schema, key], capture_output=True, text=True, timeout=3)
        if cur.returncode != 0:
            return
        if cur.stdout.strip().strip("'") == val:
            return
        if dry_run:
            print(f"[dry-run] gsettings set {schema} {key} '{val}'")
            return
        backup.record_setting(schema, key, cur.stdout.strip())
        subprocess.run(["gsettings", "set", schema, key, val], capture_output=True, timeout=3)
        print(f"[deloway-theme] gsettings set {key} -> {val}")
    except Exception as e:
        print(f"[deloway-theme] gsettings {key} failed: {e}", file=sys.stderr)


def signal_kitty_instances() -> int:
    """SIGUSR1 (reload config) to the kitty processes of THIS session only."""
    import signal
    count = 0
    for pid in session_pids("kitty"):
        try:
            os.kill(pid, signal.SIGUSR1)
            count += 1
        except (ProcessLookupError, PermissionError):
            pass
    return count


KITTY_KEYS = ("background", "foreground", "selection_background", "selection_foreground",
              "cursor", "cursor_text_color", "url_color")


def build_kitty_theme(theme: dict) -> str:
    """Colours for DeloWay's kitty profile. config/kitty/*-theme.auto.conf include this file
    (~/.config/deloway/kitty-theme.conf) after their own built-in colours."""
    term = theme["terminal"]
    lines = [
        "# DeloWay kitty colours — generated by deloway-theme-apply.py from the active theme.",
        f"# Theme: {theme['id']} — do not edit; changes are overwritten on the next theme switch.",
    ]
    lines += [f"{k:<21} {term[k]}" for k in KITTY_KEYS]
    lines += [f"color{i:<5} {c}" for i, c in enumerate(term["ansi"])]
    if "background_opacity" in term:
        lines += ["dynamic_background_opacity yes", f"background_opacity {float(term['background_opacity']):.2f}"]
    else:
        lines += ["background_opacity 1.00"]
    return "\n".join(lines) + "\n"


def sync_kitty_theme(theme: dict, config_home: Path, dry_run: bool = False) -> bool:
    """Write ~/.config/deloway/kitty-theme.conf and reload this session's kitty windows."""
    target_file = config_home / "deloway" / "kitty-theme.conf"
    changed = atomic_write_if_changed(target_file, build_kitty_theme(theme), dry_run=dry_run)
    if changed and not dry_run:
        signaled = signal_kitty_instances()
        if signaled > 0:
            print(f"[deloway-theme] Reloaded {signaled} kitty window process(es) of this session")
    return True


# ── Open GTK4 / libadwaita apps ───────────────────────────────────────────────
# GTK4 reads ~/.config/gtk-4.0/gtk.css once, when an app starts: an app that is open
# while the theme changes keeps the old colours (light/dark alone follows live). So after
# a theme change, apps that lose nothing by it are reopened on their workspace, and the
# others are named in one notification. Pamac is left alone while pacman is working.
GTK4_SAFE_RESTART = {
    "pamac-manager", "loupe", "gnome-calculator", "missioncenter", "baobab",
    "gnome-clocks", "gnome-weather", "gnome-characters", "gnome-font-viewe",
    "snapshot", "decibels", "gnome-system-mo",
}
GTK4_SKIP = {"nautilus", "quickshell", "qs", "Hyprland", "xdg-desktop-por"}


def gtk4_state(config_home: Path) -> str:
    """Fingerprint of what GTK4 apps load (gtk.css + its theme files)."""
    parts = []
    for f in sorted((config_home / "gtk-4.0").rglob("*.css")):
        try:
            parts.append(f.name + f.read_text(encoding="utf-8", errors="replace"))
        except OSError:
            pass
    return str(hash("".join(parts)))


def gtk4_windows() -> dict:
    """{pid: workspace id} of this session's windows (empty outside Hyprland)."""
    try:
        out = subprocess.run(["hyprctl", "-j", "clients"], capture_output=True, text=True, timeout=2).stdout
        return {c["pid"]: c.get("workspace", {}).get("id") for c in json.loads(out) if c.get("pid", 0) > 0}
    except Exception:
        return {}


def uses_gtk4(pid: int) -> bool:
    try:
        with open(f"/proc/{pid}/maps", encoding="utf-8", errors="replace") as f:
            for line in f:
                if "libgtk-4.so" in line or "libadwaita-1.so" in line:
                    return True
    except OSError:
        pass
    return False


def refresh_gtk4_apps(ui_language: str, dry_run: bool = False):
    home, uid = os.environ.get("HOME", ""), os.getuid()
    restart, mention = [], []
    for pid, ws in gtk4_windows().items():
        try:
            if os.stat(f"/proc/{pid}").st_uid != uid:
                continue
            with open(f"/proc/{pid}/environ", "rb") as f:
                env = dict(kv.split(b"=", 1) for kv in f.read().split(b"\0") if b"=" in kv)
            if env.get(b"HOME", b"").decode(errors="replace") != home:
                continue                      # another (nested / sandboxed) session's app
            with open(f"/proc/{pid}/comm", encoding="utf-8") as f:
                comm = f.read().strip()
            with open(f"/proc/{pid}/cmdline", "rb") as f:
                argv = [a.decode(errors="replace") for a in f.read().split(b"\0") if a]
        except (OSError, ValueError):
            continue
        if comm in GTK4_SKIP or not argv or not uses_gtk4(pid):
            continue
        busy = comm == "pamac-manager" and Path("/var/lib/pacman/db.lck").exists()
        # Reopen it as it was started: the variables that decide its config, data and language.
        keep = [f"{k.decode()}={env[k].decode(errors='replace')}" for k in
                (b"HOME", b"XDG_CONFIG_HOME", b"XDG_DATA_HOME", b"GSETTINGS_BACKEND", b"LANG", b"LANGUAGE", b"GTK_THEME")
                if k in env]
        argv = ["env"] + keep + argv
        (restart if comm in GTK4_SAFE_RESTART and not busy else mention).append((pid, ws, argv, comm))

    for pid, ws, argv, comm in restart:
        if dry_run:
            print(f"[dry-run] Would reopen {comm} on workspace {ws}")
            continue
        try:
            os.kill(pid, signal.SIGTERM)
            for _ in range(30):                     # up to 3 s for it to close
                if not Path(f"/proc/{pid}").exists():
                    break
                time.sleep(0.1)
            rule = f"[workspace {ws} silent] " if ws else ""
            deloway_hypr.dispatch("exec " + rule + shlex.join(argv))
            print(f"[deloway-theme] Reopened {comm} with the new theme.")
        except Exception as e:
            print(f"[deloway-theme] Note reopening {comm}: {e}", file=sys.stderr)

    if mention and not dry_run:
        names = sorted({c for _, _, _, c in mention})
        title = "الثيم الجديد" if ui_language == "ar" else "New theme"
        body = ("أعد فتح هذه التطبيقات لتظهر بالثيم الجديد: " if ui_language == "ar"
                else "Reopen these apps to see the new theme: ") + "، ".join(names)
        subprocess.run(["notify-send", "-a", "DeloWay", "-i", "preferences-desktop-theme-symbolic", title, body],
                       capture_output=True, check=False)


def read_user_config() -> tuple:
    """(path, dict) of deloway.json: $DELOWAY_CONFIG, else $XDG_CONFIG_HOME/deloway/deloway.json."""
    env = os.environ.get("DELOWAY_CONFIG")
    path = Path(env) if env else Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "deloway" / "deloway.json"
    try:
        with open(path, "r", encoding="utf-8") as f:
            return path, json.load(f)
    except FileNotFoundError:
        return path, {}
    except (OSError, ValueError) as e:
        print(f"[deloway-theme] Warning reading {path}: {e}", file=sys.stderr)
        return path, {}


def main():
    parser = argparse.ArgumentParser(description="DeloWay Dynamic System Theme Engine")
    parser.add_argument("--dry-run", action="store_true", help="Preview changes without writing files or setting gsettings")
    parser.add_argument("--theme", type=str, default="", help="Theme id: dark, glass, light, or a More themes id")
    parser.add_argument("--mode", type=str, default="", choices=["dark", "light"],
                        help="Deprecated: the mode comes from the theme; used only without --theme")
    parser.add_argument("--more-themes", type=str, default="", choices=["on", "off"],
                        help="Whether the More themes pack is enabled (default: deloway.json)")
    parser.add_argument("--font-scale", type=float, default=0.0, help="Override font size scale factor (e.g. 0.85, 1.0, 1.15)")
    parser.add_argument("--radius", type=float, default=-1.0, help="Shell corner radius setting in px (Settings → Appearance)")
    parser.add_argument("--revert", action="store_true",
                        help="Restore every file and setting the engine changed, as it was before its first run")
    parser.add_argument("--window-buttons", type=str, default="", choices=["", *WINDOW_BUTTON_LAYOUTS],
                        help="Only set the title-bar buttons (maximize_close | close | none), then exit")
    parser.add_argument("--file-manager", type=str, default="",
                        help="Only make this file manager (desktop id) the system's one, then exit")
    args = parser.parse_args()

    if args.window_buttons:
        sync_window_buttons(WINDOW_BUTTON_LAYOUTS[args.window_buttons],
                            Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config"), dry_run=args.dry_run)
        return

    if args.file_manager:
        _, cfg = read_user_config()
        apps = dict(cfg.get("defaultApps") or {})
        apps["fileManager"] = args.file_manager
        sync_default_file_manager({**cfg, "defaultApps": apps}, dry_run=args.dry_run)
        return

    if args.revert:
        sys.exit(1 if backup.revert(dry_run=args.dry_run) else 0)

    _, u_cfg = read_user_config()
    gtk4_before = gtk4_state(Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config"))

    # 1. Theme, font scale, system language and font family
    t_cfg = u_cfg.get("theme", {}) if isinstance(u_cfg.get("theme"), dict) else {}
    s_cfg = u_cfg.get("system", {}) if isinstance(u_cfg.get("system"), dict) else {}
    requested = args.theme or (args.mode if args.mode else t_cfg.get("themeName") or deloway_themes.default_theme())
    pack_on = (args.more_themes == "on") if args.more_themes else True
    theme_name = deloway_themes.resolve_id(str(requested).lower().strip(), pack_on)
    if theme_name != requested:
        print(f"[deloway-theme] Theme '{requested}' is not available; using '{theme_name}'.", file=sys.stderr)
    try:
        font_scale = float(t_cfg.get("fontSizeScale", 1.0))
        element_radius = float(t_cfg.get("elementRadius", 8))
    except (TypeError, ValueError):
        font_scale, element_radius = 1.0, 8.0
    font_family = t_cfg.get("fontFamily", "Cairo")
    ui_language = s_cfg.get("uiLanguage", "ar")

    if args.font_scale > 0.0:
        font_scale = args.font_scale
    if args.radius >= 0:
        element_radius = args.radius

    theme = deloway_themes.load(theme_name)
    mode = theme["mode"]
    is_dark = theme["isDark"]
    # Built-ins are always generated (switching between them stays instant and GTK3 can
    # reload them live); a pack theme only while it is the active one.
    generated = [deloway_themes.load(t) for t in deloway_themes.builtin_ids()]
    if theme["group"] != "builtin":
        generated.append(theme)

    if not args.dry_run:
        backup.activate()

    # 2. DeloWay GTK3 themes (adw-gtk3 + overrides) — switching them reloads apps live
    gtk_theme = gtk_theme_name(theme)
    color_scheme = "prefer-dark" if is_dark else "prefer-light"
    radius = radius_tokens(element_radius)

    # 3. Read authoritative system settings from gsettings
    cur_icon = get_gsettings_value("icon-theme")
    # Any Reversal variant (the DeloWay default family) follows the mode — the list
    # used to miss Reversal-black(-dark), so icons never switched. A non-Reversal
    # theme the user picked is left alone. Only installed themes are ever written:
    # a missing one leaves GTK/Qt apps with no icons at all.
    if not cur_icon or cur_icon.startswith("Reversal") or not icon_theme_installed(cur_icon):
        icon_theme = resolve_icon_theme(is_dark)
    else:
        icon_theme = cur_icon
    cursor_theme = get_gsettings_value("cursor-theme") or "default"
    # Regular weight: "Cairo Medium" named a face Cairo does not ship, and with a
    # variable-weight build it would render at 500 instead of the regular text weight.
    base_font = f"{font_family} 11"
    font_name = get_font_name_with_scale(font_scale, base_font)

    identity = "Monochrome" if theme["group"] == "builtin" else f"{theme['name']['en']} (More themes)"
    print(f"[deloway-theme] Mode: {mode} | Identity: {identity} | GTK Theme: {gtk_theme}")
    print(f"[deloway-theme] Language: {ui_language} | Font: '{font_name}' (scale: {font_scale}) | Icons: '{icon_theme}'")

    # 4. Build INI contents (CSS is generated per toolkit below)
    settings_ini_content = build_settings_ini(gtk_theme, icon_theme, cursor_theme, font_name, is_dark,
                                              window_button_layout(u_cfg))

    # 5. Target config directories (support XDG_CONFIG_HOME)
    config_home = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
    gtk3_dir = config_home / "gtk-3.0"
    gtk4_dir = config_home / "gtk-4.0"

    # 6. Toolkit files: GTK3 themes, GTK4 CSS, settings.ini, fonts, Qt/KDE
    if not args.dry_run:
        gtk3_dir.mkdir(parents=True, exist_ok=True)
        gtk4_dir.mkdir(parents=True, exist_ok=True)
    write_gtk3_themes(radius, generated, dry_run=args.dry_run)
    write_gtk4_modular_themes(gtk4_dir, radius, generated, dry_run=args.dry_run)
    prune_pack_outputs(config_home, {t["id"] for t in generated}, dry_run=args.dry_run)
    atomic_write_if_changed(gtk3_dir / "gtk.css", GTK3_USER_CSS, dry_run=args.dry_run)
    atomic_write_if_changed(gtk4_dir / "gtk.css", build_gtk4_css(radius, theme_name, font_family), dry_run=args.dry_run)
    atomic_write_if_changed(gtk3_dir / "settings.ini", settings_ini_content, dry_run=args.dry_run)
    atomic_write_if_changed(gtk4_dir / "settings.ini", settings_ini_content, dry_run=args.dry_run)
    generate_qt6ct_palette(theme, config_home, dry_run=args.dry_run)   # used if qt6ct is installed
    write_kde_color_schemes(data_home(), generated, dry_run=args.dry_run)
    write_kdeglobals(theme, font_family, font_scale, icon_theme, config_home, dry_run=args.dry_run)
    sync_dolphin_panel_side(ui_language, dry_run=args.dry_run)
    deloway_dolphin.apply(dry_run=args.dry_run)      # layout, toolbar, sidebar, Breeze style
    fonts_changed = write_fontconfig(font_family, dry_run=args.dry_run)
    apply_qt_environment(dry_run=args.dry_run)
    configure_flatpak_theming(dry_run=args.dry_run)

    # 7. Apply gsettings — these are what running apps react to (via the portal):
    #    color-scheme → libadwaita/GTK4 + Qt6; gtk-theme → GTK3 (+ Qt via gtk3 theme)
    ifc = "org.gnome.desktop.interface"
    set_gsettings_value("gtk-theme", gtk_theme, dry_run=args.dry_run)
    set_gsettings_value("color-scheme", color_scheme, dry_run=args.dry_run)
    set_gsettings_value("font-name", font_name, dry_run=args.dry_run)
    set_gsettings_value("icon-theme", icon_theme, dry_run=args.dry_run)
    set_gsettings_raw(ifc, "document-font-name", get_font_name_with_scale(font_scale, f"{font_family} 11"), dry_run=args.dry_run)
    set_gsettings_raw(ifc, "monospace-font-name", get_font_name_with_scale(font_scale, f"{TERMINAL_FONT} 11"), dry_run=args.dry_run)
    set_gsettings_raw(ifc, "font-antialiasing", "grayscale", dry_run=args.dry_run)
    set_gsettings_raw(ifc, "font-hinting", "slight", dry_run=args.dry_run)
    set_gsettings_raw("org.gnome.desktop.wm.preferences", "button-layout", window_button_layout(u_cfg), dry_run=args.dry_run)
    set_gsettings_raw(ifc, "accent-color", "slate", dry_run=args.dry_run)   # neutral fallback; CSS overrides it
    if fonts_changed and not args.dry_run:
        subprocess.run(["fc-cache", "-f"], capture_output=True, timeout=60)

    # 8. Sync system language environment (Hyprland, D-Bus, environment.d)
    sync_system_language(ui_language, dry_run=args.dry_run)

    # 9. Configure Thunar defaults & default file manager service
    configure_thunar_defaults(dry_run=args.dry_run)
    sync_default_file_manager(u_cfg, dry_run=args.dry_run)

    # 10. Kitty colours & live reload (this session's windows only)
    sync_kitty_theme(theme, config_home, dry_run=args.dry_run)

    # 11. Safely reload Nautilus if running in this session
    if not args.dry_run and session_pids("nautilus"):
        subprocess.run(["nautilus", "-q"], capture_output=True, check=False)
        print("[deloway-theme] Signaled running Nautilus to reload theme.")

    # 12. Open GTK4 / libadwaita apps (the App Store…) only read the theme when they start
    if gtk4_state(config_home) != gtk4_before:
        refresh_gtk4_apps(ui_language, dry_run=args.dry_run)

    print("[deloway-theme] Completed successfully.")


if __name__ == "__main__":
    main()
