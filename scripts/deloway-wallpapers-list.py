#!/usr/bin/env python3
"""
Deloway Wallpapers Scanner
Scans system and user directories for wallpaper images and prints a JSON list.
"""

import os
import sys
import json
import glob
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parent.parent

VALID_EXTS = {".jpg", ".jpeg", ".png", ".webp", ".jxl"}

# The wallpapers that ship with DeloWay (file name → English, Arabic).
PRESET_TITLES = {
    "01-noir-gradient.png": ("Noir Gradient", "تدرج أسود"),
    "02-monochrome-mesh.png": ("Monochrome Mesh", "شبكة أحادية"),
    "03-silk-flow.png": ("Silk Flow", "تموج الحرير"),
    "04-fluid-dunes.png": ("Fluid Dunes", "كثبان انسيابية"),
    "05-midnight-curve.png": ("Midnight Curve", "منحنى منتصف الليل"),
    "06-night-horizon.png": ("Night Horizon", "أفق ليلي"),
}

BUNDLED_DIR = PROJECT_ROOT / "assets" / "wallpapers"
MAX_ITEMS = 200


def parse_args(argv):
    """--folder <dir> (the user's wallpaper folder) and --current <file> (the wallpaper
    in use, listed even when it lives elsewhere)."""
    opts = {"folder": "", "current": ""}
    i = 0
    while i < len(argv):
        if argv[i] in ("--folder", "--current") and i + 1 < len(argv):
            opts[argv[i][2:]] = argv[i + 1]
            i += 2
        else:
            i += 1
    return opts


def item_for(path, category):
    p = Path(path)
    if p.name in PRESET_TITLES:
        name, name_ar = PRESET_TITLES[p.name]
    else:
        stem = p.stem
        if len(stem) > 3 and stem[:2].isdigit() and stem[2] in "-_ ":
            stem = stem[3:]
        name = " ".join(stem.replace("_", " ").replace("-", " ").split()) or p.name
        name_ar = ""
    return {"name": name, "name_ar": name_ar, "path": str(p), "category": category, "filename": p.name}


def images_in(folder):
    try:
        entries = sorted(os.scandir(folder), key=lambda e: e.name.lower())
    except OSError:
        return []
    return [os.path.abspath(e.path) for e in entries
            if e.is_file() and Path(e.name).suffix.lower() in VALID_EXTS and not e.name.startswith(".")]


def scan(argv=None):
    """DeloWay's own wallpapers first, then the user's folder (Settings → Wallpaper), then
    the wallpaper in use if it is somewhere else. Nothing else is scanned: Pictures and
    Downloads used to fill the list with unrelated images."""
    opts = parse_args(sys.argv[1:] if argv is None else argv)
    results, seen = [], set()

    def add(path, category):
        real = os.path.realpath(path)
        if real in seen:
            return
        seen.add(real)
        results.append(item_for(path, category))

    for f in images_in(BUNDLED_DIR):
        add(f, "Deloway Wallpapers")
    folder = os.path.expanduser(opts["folder"]) if opts["folder"] else ""
    if folder and os.path.isdir(folder):
        for f in images_in(folder):
            add(f, "My Wallpapers")
    cur = opts["current"].removeprefix("file://")
    if cur and os.path.isfile(cur) and Path(cur).suffix.lower() in VALID_EXTS:
        add(os.path.abspath(cur), "Current")

    print(json.dumps(results[:MAX_ITEMS], ensure_ascii=False))


if __name__ == "__main__":
    scan()
