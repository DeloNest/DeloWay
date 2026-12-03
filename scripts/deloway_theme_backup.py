#!/usr/bin/env python3
"""Backup and exact revert for the files and settings the DeloWay theme engine manages.

Before the engine first changes a file or a gsettings key, its original state is saved
under $XDG_STATE_HOME/deloway/theme-backup/ (a copy of the file, or a note that it did
not exist; the original value of the key). Later runs never overwrite a saved original,
so `deloway-theme-apply.py --revert` puts everything back as it was before the first
backed-up run, removes the files the engine created, and drops the backup.

Nothing is recorded unless a writer turned recording on (activate()), so other scripts
that share the helpers keep their behaviour.
"""

import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

ACTIVE = False
_manifest = None


def state_dir() -> Path:
    base = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local" / "state")
    return base / "deloway" / "theme-backup"


def _manifest_path() -> Path:
    return state_dir() / "manifest.json"


def _load() -> dict:
    global _manifest
    if _manifest is None:
        try:
            with open(_manifest_path(), encoding="utf-8") as f:
                _manifest = json.load(f)
        except (OSError, ValueError):
            _manifest = {"version": 1, "files": {}, "settings": {}}
    return _manifest


def _save():
    d = state_dir()
    d.mkdir(parents=True, exist_ok=True)
    tmp = d / f"manifest.json.tmp.{os.getpid()}"
    tmp.write_text(json.dumps(_load(), indent=1, ensure_ascii=False), encoding="utf-8")
    os.replace(tmp, _manifest_path())


def activate():
    global ACTIVE
    ACTIVE = True


def exists() -> bool:
    return _manifest_path().is_file()


def record(path) -> None:
    """Save the original state of a file (or directory tree) before it is first changed."""
    if not ACTIVE:
        return
    path = Path(path)
    key = str(path)
    m = _load()
    # Already saved, or inside a folder whose original state is saved (restoring the
    # folder restores everything in it).
    if key in m["files"] or any(str(parent) in m["files"] for parent in path.parents):
        return
    entry = {"existed": path.exists() or path.is_symlink()}
    if entry["existed"] and path.is_dir() and not path.is_symlink():
        # A folder whose every file the engine itself created (each recorded as absent),
        # e.g. a pack theme removed again: its original state is "absent", not this copy.
        files = [f for f in path.rglob("*") if f.is_file() or f.is_symlink()]
        if files and all(not m["files"].get(str(f), {"existed": True})["existed"] for f in files):
            entry = {"existed": False}
    if entry["existed"]:
        dest = state_dir() / "files" / str(len(m["files"]))
        dest.parent.mkdir(parents=True, exist_ok=True)
        if path.is_dir() and not path.is_symlink():
            shutil.copytree(path, dest, symlinks=True)
            entry["kind"] = "dir"
        else:
            shutil.copy2(path, dest, follow_symlinks=False)
            entry["kind"] = "file"
        entry["copy"] = dest.name
    m["files"][key] = entry
    _save()


def record_setting(schema: str, key: str, original: str) -> None:
    """Save a gsettings key's original value (as printed by `gsettings get`)."""
    if not ACTIVE:
        return
    m = _load()
    name = f"{schema} {key}"
    if name in m["settings"]:
        return
    m["settings"][name] = original
    _save()


def _remove(path: Path):
    if path.is_dir() and not path.is_symlink():
        shutil.rmtree(path)
    elif path.exists() or path.is_symlink():
        path.unlink()


def revert(dry_run: bool = False) -> int:
    """Restore every recorded file and setting; return the number of failures."""
    if not exists():
        print("[deloway-theme] Nothing to revert: no theme backup found at " + str(state_dir()))
        return 0
    m = _load()
    failures = 0
    for key, entry in m["files"].items():
        path = Path(key)
        try:
            if entry["existed"]:
                src = state_dir() / "files" / entry["copy"]
                print(f"[deloway-theme] restore {path}")
                if not dry_run:
                    _remove(path)
                    path.parent.mkdir(parents=True, exist_ok=True)
                    if entry.get("kind") == "dir":
                        shutil.copytree(src, path, symlinks=True)
                    else:
                        shutil.copy2(src, path, follow_symlinks=False)
            elif path.exists() or path.is_symlink():
                print(f"[deloway-theme] remove {path} (created by DeloWay)")
                if not dry_run:
                    _remove(path)
        except OSError as e:
            failures += 1
            print(f"[deloway-theme] cannot restore {path}: {e}", file=sys.stderr)
    for name, value in m["settings"].items():
        schema, key = name.split(" ", 1)
        print(f"[deloway-theme] gsettings {schema} {key} -> {value}")
        if dry_run:
            continue
        # `gsettings get` prints GVariant text; `set` parses the same text back.
        r = subprocess.run(["gsettings", "set", schema, key, value], capture_output=True, text=True, timeout=5)
        if r.returncode != 0:
            failures += 1
            print(f"[deloway-theme] cannot restore {name}: {r.stderr.strip()}", file=sys.stderr)
    if not dry_run and failures == 0:
        shutil.rmtree(state_dir())
        print("[deloway-theme] Revert complete; backup removed.")
    elif failures:
        print(f"[deloway-theme] Revert finished with {failures} failure(s); backup kept.", file=sys.stderr)
    return failures
