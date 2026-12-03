#!/usr/bin/env python3
"""DeloWay profiles: export / import every personal setting as one .deloway-profile file.

A profile is a gzip tarball holding:
  config/   deloway.json, drawer-folders.json, desktop_positions.json, display.json, notes.txt
  state/    timekeeper.json (alarms, reminders, notes), clipboard_pinned.json, launcher-state.json
  wallpaper/<name>  the current wallpaper, only when it lives outside the repo's assets
  manifest.json

Secrets (spotify-token), generated files (hyprland.conf, *-theme.conf) and the shell link
are never included.

Usage:
  deloway-profile.py export [path]   → {"success", "path"}
  deloway-profile.py import <path>   → {"success", "backup"}  (current settings backed up first)
  deloway-profile.py list            → {"profiles": [{"path", "name", "size", "mtime"}]}
"""
import io
import json
import os
import sys
import tarfile
import time

HOME = os.path.expanduser("~")
CONFIG = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config"), "deloway")
STATE = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.join(HOME, ".local", "state"), "deloway")
DATA = os.path.join(os.environ.get("XDG_DATA_HOME") or os.path.join(HOME, ".local", "share"), "deloway")
PROJECT = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))

CONFIG_FILES = ["deloway.json", "drawer-folders.json", "desktop_positions.json", "display.json", "notes.txt"]
STATE_FILES = ["timekeeper.json", "clipboard_pinned.json", "launcher-state.json"]
EXT = ".deloway-profile"
FORMAT = 1


def out(obj):
    print(json.dumps(obj, ensure_ascii=False))


def add_bytes(tar, name, data):
    info = tarfile.TarInfo(name)
    info.size = len(data)
    info.mtime = int(time.time())
    info.mode = 0o600
    tar.addfile(info, io.BytesIO(data))


def current_wallpaper():
    try:
        with open(os.path.join(CONFIG, "deloway.json"), encoding="utf-8") as f:
            cfg = json.load(f)
    except (OSError, ValueError):
        return None
    wp = (cfg.get("theme") or {}).get("wallpaper")
    if isinstance(wp, str):
        wp = wp.removeprefix("file://")
        if os.path.isfile(wp) and not os.path.realpath(wp).startswith(PROJECT + os.sep):
            return wp
    return None


def write_profile(path, include_wallpaper=True):
    files = []
    with tarfile.open(path, "w:gz") as tar:
        for base, prefix, names in ((CONFIG, "config", CONFIG_FILES), (STATE, "state", STATE_FILES)):
            for name in names:
                src = os.path.join(base, name)
                if os.path.isfile(src):
                    tar.add(src, arcname=f"{prefix}/{name}")
                    files.append(f"{prefix}/{name}")
        wp = current_wallpaper() if include_wallpaper else None
        if wp:
            tar.add(wp, arcname="wallpaper/" + os.path.basename(wp))
            files.append("wallpaper/" + os.path.basename(wp))
        manifest = {"format": FORMAT, "created": int(time.time()), "host": os.uname().nodename,
                    "files": files, "wallpaper": os.path.basename(wp) if wp else ""}
        add_bytes(tar, "manifest.json", json.dumps(manifest, ensure_ascii=False, indent=2).encode())
    os.chmod(path, 0o600)
    return files


def export(path=None):
    if not path:
        stamp = time.strftime("%Y-%m-%d_%H%M")
        folder = os.path.join(HOME, "Documents") if os.path.isdir(os.path.join(HOME, "Documents")) else HOME
        path = os.path.join(folder, f"deloway-{stamp}{EXT}")
    path = os.path.abspath(os.path.expanduser(path))
    try:
        files = write_profile(path)
    except OSError as e:
        return {"success": False, "error": str(e)}
    return {"success": True, "path": path, "files": files}


def safe_members(tar):
    """Only the known file names, as regular files: no links, no paths outside the profile."""
    allowed = {f"config/{n}" for n in CONFIG_FILES} | {f"state/{n}" for n in STATE_FILES} | {"manifest.json"}
    for m in tar.getmembers():
        if not m.isfile():
            continue
        if m.name in allowed:
            yield m
        elif m.name.startswith("wallpaper/") and m.name.count("/") == 1 and not m.name.endswith("/") \
                and ".." not in m.name and not m.name.startswith("wallpaper/."):
            yield m


def import_profile(path):
    path = os.path.abspath(os.path.expanduser(path))
    try:
        tar = tarfile.open(path, "r:gz")
    except (OSError, tarfile.TarError) as e:
        return {"success": False, "error": f"not a DeloWay profile: {e}"}
    with tar:
        members = {m.name: m for m in safe_members(tar)}
        if "manifest.json" not in members:
            return {"success": False, "error": "not a DeloWay profile: manifest.json missing"}
        manifest = json.load(tar.extractfile(members["manifest.json"]))
        if manifest.get("format", 0) > FORMAT:
            return {"success": False, "error": "profile was made by a newer DeloWay"}

        # Undo point: the current settings, in the same format.
        os.makedirs(os.path.join(CONFIG, "backups"), exist_ok=True)
        backup = os.path.join(CONFIG, "backups", f"before-import-{time.strftime('%Y-%m-%d_%H%M%S')}{EXT}")
        write_profile(backup)

        wallpaper_path = ""
        for name, m in members.items():
            if name == "manifest.json":
                continue
            prefix, base = name.split("/", 1)
            dest_dir = {"config": CONFIG, "state": STATE, "wallpaper": os.path.join(DATA, "wallpapers")}[prefix]
            os.makedirs(dest_dir, exist_ok=True)
            dest = os.path.join(dest_dir, base)
            data = tar.extractfile(m).read()
            tmp = dest + ".import-tmp"
            with open(tmp, "wb") as f:
                f.write(data)
            os.replace(tmp, dest)            # atomic: the shell never reads half a file
            if prefix == "wallpaper":
                wallpaper_path = dest

    # The imported config still points at the wallpaper's path on the old machine.
    if wallpaper_path:
        cfg_path = os.path.join(CONFIG, "deloway.json")
        try:
            with open(cfg_path, encoding="utf-8") as f:
                cfg = json.load(f)
            cfg.setdefault("theme", {})["wallpaper"] = wallpaper_path
            tmp = cfg_path + ".import-tmp"
            with open(tmp, "w", encoding="utf-8") as f:
                json.dump(cfg, f, ensure_ascii=False, indent=2)
            os.replace(tmp, cfg_path)
        except (OSError, ValueError):
            pass
    return {"success": True, "backup": backup, "files": sorted(n for n in members if n != "manifest.json")}


def list_profiles():
    seen, found = set(), []
    for folder in (HOME, os.path.join(HOME, "Documents"), os.path.join(HOME, "Downloads"),
                   os.path.join(HOME, "Desktop"), os.path.join(CONFIG, "backups")):
        try:
            names = os.listdir(folder)
        except OSError:
            continue
        for n in names:
            p = os.path.realpath(os.path.join(folder, n))
            if n.endswith(EXT) and os.path.isfile(p) and p not in seen:
                seen.add(p)
                st = os.stat(p)
                found.append({"path": p, "name": n, "size": st.st_size, "mtime": int(st.st_mtime),
                              "backup": folder.endswith("backups")})
    found.sort(key=lambda x: x["mtime"], reverse=True)
    return {"profiles": found}


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else "list"
    if cmd == "export":
        out(export(sys.argv[2] if len(sys.argv) > 2 else None))
    elif cmd == "import" and len(sys.argv) > 2:
        out(import_profile(sys.argv[2]))
    elif cmd == "list":
        out(list_profiles())
    else:
        out({"success": False, "error": "usage: deloway-profile.py export [path] | import <path> | list"})
        sys.exit(2)


if __name__ == "__main__":
    main()
