#!/usr/bin/env python3
"""DeloWay startup apps — the user's ~/.config/autostart, managed and run by DeloWay.

Hyprland does not read the XDG autostart folder, so DeloWay runs it itself, once per
session. Only the user's own entries are used (added from the Time capsule or by the
apps themselves): the system's /etc/xdg/autostart list is left out on purpose, it holds
desktop-specific helpers (a second polkit agent, indexers, other desktops' trays) that
would clash with this session.

  list                 JSON: [{id, name, icon, exec, enabled}]
  set <id> on|off      enable / disable (Hidden= in the user's entry)
  add <desktop-id>     add an installed app (copied from its .desktop file)
  remove <id>          delete the user's entry
  run                  start every enabled entry, once per Hyprland session
"""
import configparser
import json
import os
import shlex
import subprocess
import sys
from pathlib import Path

HOME = Path.home()
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config")
AUTOSTART = CONFIG / "autostart"
DATA_DIRS = [Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local/share")] + \
            [Path(d) for d in (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":") if d]
DESKTOP_NAMES = {"Hyprland", "DeloWay"}
SECTION = "Desktop Entry"


def parse(path):
    cp = configparser.ConfigParser(interpolation=None, strict=False)
    cp.optionxform = str
    try:
        cp.read(path, encoding="utf-8")
    except (configparser.Error, OSError, UnicodeDecodeError):
        return None
    return cp if cp.has_section(SECTION) else None


def localized(sec, key):
    lang = (os.environ.get("LANG") or "").split(".")[0]
    keys = ([f"{key}[{lang}]", f"{key}[{lang.split('_')[0]}]"] if lang else []) + [key]
    for k in keys:
        if k in sec:
            return sec[k]
    return ""


def enabled(sec):
    return sec.get("Hidden", "false").lower() != "true" and \
        sec.get("X-GNOME-Autostart-enabled", "true").lower() != "false"


def shown_here(sec):
    only = [x for x in sec.get("OnlyShowIn", "").split(";") if x]
    never = [x for x in sec.get("NotShowIn", "").split(";") if x]
    if only and not DESKTOP_NAMES.intersection(only):
        return False
    return not DESKTOP_NAMES.intersection(never)


def entries():
    out = []
    if not AUTOSTART.is_dir():
        return out
    for p in sorted(AUTOSTART.glob("*.desktop")):
        cp = parse(p)
        if not cp:
            continue
        sec = cp[SECTION]
        if sec.get("Type", "Application") != "Application" or not shown_here(sec):
            continue
        out.append({"id": p.name, "name": localized(sec, "Name") or p.stem, "icon": sec.get("Icon", ""),
                    "exec": sec.get("Exec", ""), "enabled": enabled(sec)})
    out.sort(key=lambda e: e["name"].lower())
    return out


def safe_id(name):
    if not name.endswith(".desktop") or "/" in name or name.startswith("."):
        sys.exit("bad id")
    return name


def write(cp, path):
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(path.name + ".tmp")
    with open(tmp, "w", encoding="utf-8") as f:
        cp.write(f, space_around_delimiters=False)
    os.replace(tmp, path)


def cmd_set(name, state):
    path = AUTOSTART / safe_id(name)
    cp = parse(path)
    if not cp:
        sys.exit("not found")
    sec = cp[SECTION]
    on = state == "on"
    sec["Hidden"] = "false" if on else "true"
    if "X-GNOME-Autostart-enabled" in sec:
        sec["X-GNOME-Autostart-enabled"] = "true" if on else "false"
    write(cp, path)


def cmd_add(desktop_id):
    desktop_id = safe_id(desktop_id)
    for d in DATA_DIRS:
        src = d / "applications" / desktop_id
        cp = parse(src) if src.is_file() else None
        if cp:
            sec = cp[SECTION]
            for k in ("Hidden", "X-GNOME-Autostart-enabled", "OnlyShowIn", "NotShowIn"):
                sec.pop(k, None)
            write(cp, AUTOSTART / desktop_id)
            return
    sys.exit("app not found")


def cmd_remove(name):
    path = AUTOSTART / safe_id(name)
    if path.is_file():
        path.unlink()


def strip_field_codes(cmd):
    out = []
    for arg in shlex.split(cmd):
        if arg in ("%f", "%F", "%u", "%U", "%d", "%D", "%n", "%N", "%i", "%c", "%k", "%v", "%m"):
            continue
        out.append(arg.replace("%%", "%"))
    return out


def cmd_run():
    # Once per Hyprland session: a shell restart must not start everything again.
    sig = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE") or "nosig"
    marker = Path(os.environ.get("XDG_RUNTIME_DIR") or "/tmp") / "deloway" / f"startup-{sig}"
    if marker.exists():
        return
    marker.parent.mkdir(parents=True, exist_ok=True)
    marker.touch()
    for e in entries():
        if not e["enabled"] or not e["exec"]:
            continue
        cp = parse(AUTOSTART / e["id"])
        sec = cp[SECTION] if cp else {}
        tryexec = sec.get("TryExec", "")
        if tryexec and not any(os.access(os.path.join(p, tryexec), os.X_OK)
                               for p in os.environ.get("PATH", "").split(":")) and not os.access(tryexec, os.X_OK):
            continue
        try:
            argv = strip_field_codes(e["exec"])
            if argv:
                subprocess.Popen(argv, start_new_session=True, stdin=subprocess.DEVNULL,
                                 stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                                 cwd=sec.get("Path") or str(HOME))
        except (OSError, ValueError):
            continue


def main():
    a = sys.argv[1:]
    if not a or a[0] == "list":
        print(json.dumps(entries(), ensure_ascii=False))
    elif a[0] == "set" and len(a) == 3 and a[2] in ("on", "off"):
        cmd_set(a[1], a[2])
    elif a[0] == "add" and len(a) == 2:
        cmd_add(a[1])
    elif a[0] == "remove" and len(a) == 2:
        cmd_remove(a[1])
    elif a[0] == "run":
        cmd_run()
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
