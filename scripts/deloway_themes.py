#!/usr/bin/env python3
"""DeloWay theme data: one JSON file per theme, expanded into every token set.

shell/theme/themes/<id>.json   built-in themes (Dark, Glass, Light), always available
shell/theme/pack/<id>.json     "More themes" pack, used only while the pack is enabled
shell/theme/tokens.json        how a theme file becomes shell colours, GTK, KDE, Qt and
                               terminal colours; shell/theme/ThemeData.js applies the same
                               rules in the shell, so both read one source of truth.

CLI:
  deloway_themes.py list [--pack]          ids, one per line
  deloway_themes.py show <id>              the expanded theme as JSON
  deloway_themes.py check                  validate every theme file (exit 1 on errors)
  deloway_themes.py contrast [<id>...]     WCAG table for the text/surface pairs
"""

import json
import re
import sys
from pathlib import Path

PROJECT_DIR = Path(__file__).resolve().parent.parent
THEME_DIR = PROJECT_DIR / "shell" / "theme"
BUILTIN_DIR = THEME_DIR / "themes"
PACK_DIR = THEME_DIR / "pack"
TOKENS_PATH = THEME_DIR / "tokens.json"

ID_RE = re.compile(r"^[a-z0-9]+(?:-[a-z0-9]+)*$")
HEX_RE = re.compile(r"^#[0-9a-fA-F]{6}$")
SECTIONS = ("colors", "shell", "window", "gtk", "kde", "qt", "terminal")

_tokens_cache = None


def tokens() -> dict:
    global _tokens_cache
    if _tokens_cache is None:
        with open(TOKENS_PATH, encoding="utf-8") as f:
            _tokens_cache = json.load(f)
    return _tokens_cache


def default_theme() -> str:
    return tokens()["defaultTheme"]


def builtin_ids() -> list:
    return list(tokens()["builtin"])


def pack_ids() -> list:
    if not PACK_DIR.is_dir():
        return []
    return sorted(p.stem for p in PACK_DIR.glob("*.json") if ID_RE.match(p.stem))


def theme_path(theme_id: str):
    """File of a theme id, or None for an unknown / malformed id."""
    if not isinstance(theme_id, str) or not ID_RE.match(theme_id):
        return None
    if theme_id in builtin_ids():
        return BUILTIN_DIR / f"{theme_id}.json"
    p = PACK_DIR / f"{theme_id}.json"
    return p if p.is_file() else None


def resolve_id(theme_id: str, pack_enabled: bool) -> str:
    """The theme that is actually used: built-ins always, pack themes only while the pack
    is on and their file exists; anything else falls back to the default."""
    if theme_id in builtin_ids():
        return theme_id
    if pack_enabled and theme_path(theme_id) is not None:
        return theme_id
    return default_theme()


def load_raw(theme_id: str) -> dict:
    p = theme_path(theme_id)
    if p is None:
        raise KeyError(f"unknown theme: {theme_id}")
    with open(p, encoding="utf-8") as f:
        return json.load(f)


# ── Expansion (mirrored by shell/theme/ThemeData.js) ─────────────────────────────

def _lookup(theme: dict, path: str):
    cur = theme
    for part in path.split("."):
        if not isinstance(cur, dict) or cur.get(part) is None:
            return None
        cur = cur[part]
    return cur


def _resolve(theme: dict, spec):
    if isinstance(spec, dict):
        return _resolve(theme, spec["dark" if theme.get("isDark") else "light"])
    if isinstance(spec, str) and not spec.startswith("#") and "(" not in spec:
        for alt in spec.split("|"):
            v = _lookup(theme, alt)
            if v is not None:
                return v
        return None
    return spec


def _section(theme: dict, name: str) -> dict:
    out = {}
    for key, spec in tokens()["derive"][name].items():
        v = _resolve(theme, spec)
        if v is not None:
            out[key] = v
    out.update((theme.get("overrides") or {}).get(name) or {})
    return out


def expand(raw: dict) -> dict:
    t = json.loads(json.dumps(raw))
    if not t.get("inverse"):
        t["inverse"] = _section(t, "inverse")
    for name in SECTIONS:
        t[name] = _section(t, name)
    ansi = t.get("ansi") or []
    t["terminal"]["ansi"] = list(ansi)
    shell_ansi = (t.get("overrides") or {}).get("shellAnsi")
    t["shellAnsi"] = shell_ansi or {f"color{i}": c for i, c in enumerate(ansi)}
    t["isGlass"] = (t.get("material") or {}).get("kind") == "glass"
    t["mode"] = "glass" if t["isGlass"] else ("dark" if t.get("isDark") else "light")
    return t


def load(theme_id: str) -> dict:
    return expand(load_raw(theme_id))


# ── Contrast (WCAG 2.x) ───────────────────────────────────────────────────────

def _lin(c: float) -> float:
    return c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4


def luminance(hex_color: str) -> float:
    h = hex_color.lstrip("#")[:6]
    r, g, b = (int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
    return 0.2126 * _lin(r) + 0.7152 * _lin(g) + 0.0722 * _lin(b)


def contrast(a: str, b: str) -> float:
    la, lb = sorted((luminance(a), luminance(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)


# Body text (primary, secondary) must reach 4.5:1 on every surface; tertiary (meta) text
# 4.5:1 on the resting surfaces and 3:1 on hover/active ones; the functional accent 3:1
# against the surfaces it marks (WCAG 1.4.11) and its own label 4.5:1 on it.
RESTING = ("base", "alt", "layer1")
RAISED = ("layer2", "hover", "active")


def contrast_rows(t: dict) -> list:
    rows = []
    s = t["surface"]
    for level in ("primary", "secondary", "tertiary"):
        fg = t["text"][level]
        for surf in RESTING + RAISED:
            need = 4.5 if (level != "tertiary" or surf in RESTING) else 3.0
            rows.append((f"text.{level}", f"surface.{surf}", fg, s[surf], contrast(fg, s[surf]), need))
    acc = t.get("accent")
    if acc:
        for surf in RESTING + ("hover",):
            rows.append(("accent.color", f"surface.{surf}", acc["color"], s[surf], contrast(acc["color"], s[surf]), 3.0))
        rows.append(("accent.on", "accent.color", acc["on"], acc["color"], contrast(acc["on"], acc["color"]), 4.5))
    return rows


# ── Validation ───────────────────────────────────────────────────────────────

REQUIRED = {
    "surface": ("base", "alt", "layer1", "layer2", "hover", "active"),
    "border": ("subtle", "normal", "strong"),
    "text": ("primary", "secondary", "tertiary"),
    "semantic": ("danger", "warning", "success"),
}


def _hue_spread(hex_color: str) -> int:
    h = hex_color.lstrip("#")
    rgb = [int(h[i:i + 2], 16) for i in (0, 2, 4)]
    return max(rgb) - min(rgb)


def validate(theme_id: str, raw: dict) -> list:
    errs = []
    if raw.get("schema") != 1:
        errs.append("schema must be 1")
    if raw.get("id") != theme_id:
        errs.append(f"id {raw.get('id')!r} does not match the file name")
    group = "builtin" if theme_id in builtin_ids() else "pack"
    if raw.get("group") != group:
        errs.append(f"group must be {group!r}")
    name = raw.get("name") or {}
    if not (isinstance(name.get("ar"), str) and name["ar"].strip() and isinstance(name.get("en"), str) and name["en"].strip()):
        errs.append("name.ar and name.en are required")
    if not isinstance(raw.get("isDark"), bool):
        errs.append("isDark must be true or false")
    for sect, keys in REQUIRED.items():
        for k in keys:
            v = (raw.get(sect) or {}).get(k)
            if not (isinstance(v, str) and HEX_RE.match(v)):
                errs.append(f"{sect}.{k} must be #rrggbb")
    ansi = raw.get("ansi")
    if not (isinstance(ansi, list) and len(ansi) == 16 and all(isinstance(c, str) and HEX_RE.match(c) for c in ansi)):
        errs.append("ansi must list 16 #rrggbb colours")
    acc = raw.get("accent")
    src = raw.get("source") or {}
    if group == "pack":
        if not (isinstance(acc, dict) and HEX_RE.match(str(acc.get("color"))) and HEX_RE.match(str(acc.get("on")))):
            errs.append("pack themes need accent.color and accent.on")
        if not str(src.get("url", "")).startswith("https://"):
            errs.append("pack themes need source.url (the official palette)")
        if not src.get("license"):
            errs.append("pack themes need source.license")
        if (raw.get("material") or {}).get("kind") == "glass":
            errs.append("pack themes are solid only")
    else:
        if acc is not None:
            errs.append("built-in themes have no accent (strict monochrome)")
        for sect in ("surface", "border", "text"):
            for k, v in (raw.get(sect) or {}).items():
                if isinstance(v, str) and HEX_RE.match(v) and _hue_spread(v) > 40:
                    errs.append(f"built-in {sect}.{k} {v} is not neutral")
    if not errs:
        t = expand(raw)
        for a, b, fg, bg, ratio, need in contrast_rows(t):
            if ratio + 1e-9 < need:
                errs.append(f"contrast {a} {fg} on {b} {bg} = {ratio:.2f} < {need}")
    return errs


def all_ids() -> list:
    return builtin_ids() + pack_ids()


def main(argv) -> int:
    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__)
        return 0
    cmd, rest = argv[0], argv[1:]
    if cmd == "list":
        ids = builtin_ids() + (pack_ids() if "--pack" in rest else [])
        print("\n".join(ids))
        return 0
    if cmd == "show" and rest:
        print(json.dumps(load(rest[0]), indent=2, ensure_ascii=False))
        return 0
    if cmd == "check":
        bad = 0
        for tid in all_ids():
            errs = validate(tid, load_raw(tid))
            for e in errs:
                print(f"✗ {tid}: {e}")
            bad += len(errs)
        stray = [p.name for p in PACK_DIR.glob("*") if PACK_DIR.is_dir() and not (p.suffix == ".json" and ID_RE.match(p.stem))]
        for s in stray:
            print(f"✗ pack/{s}: not a <id>.json theme file")
        bad += len(stray)
        if not bad:
            print(f"✔ {len(all_ids())} theme files valid")
        return 1 if bad else 0
    if cmd == "contrast":
        for tid in rest or all_ids():
            t = load(tid)
            print(f"\n{tid}")
            for a, b, fg, bg, ratio, need in contrast_rows(t):
                mark = "✔" if ratio + 1e-9 >= need else "✗"
                print(f"  {mark} {a:<15} {fg} on {b:<15} {bg}  {ratio:5.2f}  (≥{need})")
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
