#!/usr/bin/env python3
"""One door to Hyprland for every DeloWay helper, on both config generations.

Hyprland 0.57 dropped the hyprlang (.conf) config for Lua: `hyprctl keyword` no longer
works and `hyprctl dispatch X` runs `hl.dispatch(X)`, so X must be a Lua dispatcher
(`hl.dsp.focus({ workspace = 3 })`). DeloWay keeps writing the classic syntax everywhere
(config/*.conf, shortcuts.json, the shell) and this module translates it when the running
Hyprland is a Lua one:

  dispatch("workspace 3")           -> hyprctl dispatch / Lua hl.dsp.* expression
  keyword("input:kb_layout", "us")  -> hyprctl keyword / hyprctl eval 'hl.config({...})'
  conf_to_lua(path)                 -> a complete hyprland.lua from a .conf (sources inlined)

CLI (used by the shell and shell scripts):
  deloway_hypr.py dispatch <legacy dispatcher and args…>
  deloway_hypr.py keyword <key> <value…>
  deloway_hypr.py batch "keyword a b; dispatch c d; …"
  deloway_hypr.py reload            regenerate ~/.config/deloway/hyprland.lua, then reload
  deloway_hypr.py conf2lua <in.conf> [out.lua]
  deloway_hypr.py lua-dispatch <legacy…>   print the Lua expression only
  deloway_hypr.py mode              print "lua" or "conf"
"""
import json
import os
import re
import subprocess
import sys

LUA_MIN = (0, 57)
_mode = None


# ── Which Hyprland are we talking to ────────────────────────────────────────────────
def parse_version(text):
    m = re.search(r"(\d+)\.(\d+)", text or "")
    return (int(m.group(1)), int(m.group(2))) if m else None


def lua_mode():
    """True when the running (or installed) Hyprland only understands Lua."""
    global _mode
    if _mode is not None:
        return _mode
    env = os.environ.get("DELOWAY_HYPR_LUA")
    if env in ("0", "1"):
        _mode = env == "1"
        return _mode
    ver = None
    try:
        out = subprocess.run(["hyprctl", "version", "-j"], capture_output=True, text=True, timeout=2).stdout
        ver = parse_version(json.loads(out).get("tag", "") or json.loads(out).get("version", ""))
    except Exception:
        pass
    if ver is None:
        try:
            out = subprocess.run(["Hyprland", "--version"], capture_output=True, text=True, timeout=3).stdout
            ver = parse_version(re.sub(r"^.*?Hyprland\s*", "", out, flags=re.S))
        except Exception:
            pass
    _mode = bool(ver and ver >= LUA_MIN)
    return _mode


# ── Lua literals ────────────────────────────────────────────────────────────────────
def luastr(s):
    s = str(s).replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\r", "")
    return f'"{s}"'


def luaval(v):
    """A config value from the classic syntax as a Lua literal (numbers, booleans, strings)."""
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return repr(v)
    t = str(v).strip()
    if t in ("true", "yes", "on"):
        return "true"
    if t in ("false", "no", "off"):
        return "false"
    if re.fullmatch(r"-?\d+", t):
        return str(int(t))
    if re.fullmatch(r"-?\d*\.\d+|-?\d+\.\d*", t):
        return t
    return luastr(t)


def luakey(k):
    return k if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", k) else f"[{luastr(k)}]"


def luatable(d):
    return "{ " + ", ".join(f"{luakey(k)} = {v}" for k, v in d.items()) + " }"


def _num(t):
    return luaval(t) if re.fullmatch(r"[-+]?\d+(\.\d+)?", t.strip()) else luastr(t.strip())


# ── Dispatchers ─────────────────────────────────────────────────────────────────────
DIR = {"l": "left", "r": "right", "u": "up", "t": "up", "d": "down", "b": "down"}


class Unsupported(ValueError):
    pass


def lua_dispatch(name, arg="", mouse=False):
    """The Lua expression for a classic dispatcher and its argument string."""
    name, arg = name.strip().lower(), (arg or "").strip()
    a = [x.strip() for x in arg.split(",")] if arg else []

    def win(i):            # optional window selector at position i ("address:0x…", "class:…")
        return {"window": luastr(a[i])} if len(a) > i and a[i] else {}

    if name in ("exec", "execr"):
        m = re.match(r"\[(.*?)\]\s*(.*)", arg, re.S)
        if m:                                    # exec [float; size 800 600] cmd
            return f"hl.dsp.exec_cmd({luastr(m.group(2))}, {luastr(m.group(1))})"
        return f"hl.dsp.exec_cmd({luastr(arg)})"
    if name == "global":
        return f"hl.dsp.global({luastr(arg)})"
    if name == "workspace":
        return f"hl.dsp.focus({luatable({'workspace': luastr(arg)})})"
    if name in ("movetoworkspace", "movetoworkspacesilent"):
        t = {"workspace": luastr(a[0])}
        t.update(win(1))
        if name.endswith("silent"):
            t["follow"] = "false"
        return f"hl.dsp.window.move({luatable(t)})"
    if name == "focuswindow":
        return f"hl.dsp.focus({luatable({'window': luastr(arg)})})"
    if name == "movefocus":
        return f"hl.dsp.focus({luatable({'direction': luastr(DIR.get(arg, arg))})})"
    if name == "movewindow":
        if mouse or not arg:
            return "hl.dsp.window.drag()"
        if arg.startswith("mon:"):
            return f"hl.dsp.window.move({luatable({'monitor': luastr(arg[4:])})})"
        return f"hl.dsp.window.move({luatable({'direction': luastr(DIR.get(arg, arg))})})"
    if name == "resizewindow":
        return "hl.dsp.window.resize()"
    if name == "resizeactive":
        x, y = (arg.split() + ["0", "0"])[:2]
        return f"hl.dsp.window.resize({luatable({'x': _num(x), 'y': _num(y), 'relative': 'true'})})"
    if name in ("killactive", "closewindow"):
        return f"hl.dsp.window.close({luatable(win(0)) if win(0) else ''})"
    if name == "forcekillactive" or name == "killwindow":
        return f"hl.dsp.window.kill({luatable(win(0)) if win(0) else ''})"
    if name == "togglefloating":
        t = {"action": luastr("toggle")}
        t.update(win(0))
        return f"hl.dsp.window.float({luatable(t)})"
    if name == "pin":
        return f"hl.dsp.window.pin({luatable(win(0)) if win(0) else ''})"
    if name == "fullscreen":
        mode = "maximized" if a[:1] == ["1"] else "fullscreen"
        return f"hl.dsp.window.fullscreen({luatable({'mode': luastr(mode)})})"
    if name == "fullscreenstate":
        i, c = (arg.split() + ["-1", "-1"])[:2]
        return f"hl.dsp.window.fullscreen_state({luatable({'internal': i, 'client': c})})"
    if name == "layoutmsg":
        return f"hl.dsp.layout({luastr(arg)})"
    if name == "togglegroup":
        return "hl.dsp.group.toggle()"
    if name == "changegroupactive":
        return "hl.dsp.group.prev()" if arg in ("b", "prev") else "hl.dsp.group.next()"
    if name == "togglespecialworkspace":
        return f"hl.dsp.workspace.toggle_special({luastr(arg) if arg else ''})"
    if name == "submap":
        return f"hl.dsp.submap({luastr(arg)})"
    if name == "sendshortcut":
        t = {"mods": luastr(a[0] if a else ""), "key": luastr(a[1] if len(a) > 1 else "")}
        if len(a) > 2 and a[2] and a[2] != "activewindow":
            t["window"] = luastr(a[2])
        return f"hl.dsp.send_shortcut({luatable(t)})"
    if name == "dpms":
        act = {"on": "on", "off": "off", "toggle": "toggle"}.get(a[0] if a else "toggle", "toggle")
        t = {"action": luastr(act)}
        if len(a) > 1:
            t["monitor"] = luastr(a[1])
        return f"hl.dsp.dpms({luatable(t)})"
    if name == "exit":
        return "hl.dsp.exit()"
    if name == "pass":
        return f"hl.dsp.pass({luatable({'window': luastr(arg)})})"
    if name == "centerwindow":
        return "hl.dsp.window.center()"
    raise Unsupported(f"no Lua translation for dispatcher '{name}'")


def split_dispatch(text):
    text = text.strip()
    name, _, arg = text.partition(" ")
    return name, arg.strip()


# ── Keywords ────────────────────────────────────────────────────────────────────────
BIND_FLAGS = {"l": "locked", "e": "repeating", "r": "release", "n": "non_consuming", "m": "mouse",
              "t": "transparent", "i": "ignore_mods", "p": "dont_inhibit", "o": "long_press",
              "c": "click", "g": "drag", "u": "submap_universal"}


def keystring(mods, key):
    parts = [m for m in re.split(r"[\s_+]+", mods.strip()) if m] + [key.strip()]
    return " + ".join(parts)


def lua_bind(kw, value):
    """`bind[flags] = MODS, key, dispatcher, arg` as an hl.bind(...) call."""
    flags = kw[4:]
    fields = [f.strip() for f in value.split(",")]
    mods, key = fields[0], fields[1] if len(fields) > 1 else ""
    rest = fields[2:]
    opts = {}
    if "d" in flags:
        opts["description"] = luastr(rest[0] if rest else "")
        rest = rest[1:]
    for f in flags:
        if f in BIND_FLAGS:
            opts[BIND_FLAGS[f]] = "true"
    disp = rest[0] if rest else ""
    arg = ", ".join(rest[1:])
    expr = lua_dispatch(disp, arg, mouse="m" in flags)
    o = f", {luatable(opts)}" if opts else ""
    return f"hl.bind({luastr(keystring(mods, key))}, {expr}{o})"


def lua_unbind(value):
    mods, _, key = value.partition(",")
    return f"hl.unbind({luastr(keystring(mods, key))})"


def nest(path, val_lua):
    """`a:b:c` + value -> `{ a = { b = { c = value } } }`. Lua names use '_' for '-'
    (input:touchpad:tap-to-click is input.touchpad.tap_to_click)."""
    out = val_lua
    for part in reversed(path.replace("-", "_").split(":")):
        out = "{ " + f"{luakey(part)} = {out}" + " }"
    return out


def lua_monitor(value):
    f = [x.strip() for x in value.split(",")]
    if len(f) >= 2 and f[1] == "disable":
        return f"hl.monitor({luatable({'output': luastr(f[0]), 'disabled': 'true'})})"
    t = {"output": luastr(f[0] if f else "")}
    for k, i in (("mode", 1), ("position", 2), ("scale", 3)):
        if len(f) > i and f[i]:
            t[k] = _num(f[i]) if k == "scale" else luastr(f[i])
    extra = f[4:]
    for j in range(0, len(extra) - 1, 2):
        t[extra[j]] = luaval(extra[j + 1])
    return f"hl.monitor({luatable(t)})"


def lua_keyword(key, value):
    key = key.strip()
    if key == "env":
        k, _, v = value.partition(",")
        return f"hl.env({luastr(k.strip())}, {luastr(v.strip())})"
    if key == "monitor":
        return lua_monitor(value)
    if key.startswith("bind"):
        return lua_bind(key, value)
    if key == "unbind":
        return lua_unbind(value)
    if key in ("exec", "exec-once"):
        return f"hl.exec_cmd({luastr(value)})"
    return f"hl.config({nest(key, luaval(value))})"


# ── Running things ──────────────────────────────────────────────────────────────────
def _hyprctl(args, instance=None):
    cmd = ["hyprctl"] + (["-i", instance] if instance else []) + args
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=5)
        return r.returncode, (r.stdout or "") + (r.stderr or "")
    except Exception as e:
        return 1, str(e)


def dispatch(text, instance=None):
    if not lua_mode():
        return _hyprctl(["dispatch", *text.split(" ", 1)], instance)
    name, arg = split_dispatch(text)
    return _hyprctl(["dispatch", lua_dispatch(name, arg)], instance)


def keyword(key, value, instance=None):
    if not lua_mode():
        return _hyprctl(["keyword", key, value], instance)
    return _hyprctl(["eval", lua_keyword(key, value)], instance)


def batch(text, instance=None):
    """A `hyprctl --batch` string ("keyword a b ; dispatch c d") on either generation."""
    if not lua_mode():
        return _hyprctl(["--batch", text], instance)
    lines = []
    for cmd in (c.strip() for c in text.split(";")):
        if not cmd:
            continue
        verb, _, rest = cmd.partition(" ")
        if verb == "keyword":
            k, _, v = rest.strip().partition(" ")
            lines.append(lua_keyword(k, v))
        elif verb == "dispatch":
            n, a = split_dispatch(rest)
            lines.append(f"hl.dispatch({lua_dispatch(n, a)})")
        elif verb == "reload":
            return reload(instance)
    return _hyprctl(["eval", "\n".join(lines)], instance) if lines else (0, "")


DELOWAY_CONF = os.path.expanduser("~/.config/deloway/hyprland.conf")


def reload(instance=None):
    if lua_mode() and os.path.isfile(DELOWAY_CONF):
        try:
            write_lua(DELOWAY_CONF, os.path.splitext(DELOWAY_CONF)[0] + ".lua")
        except Exception as e:
            print(f"conf2lua: {e}", file=sys.stderr)
    return _hyprctl(["reload"], instance)


# ── A whole .conf file -> hyprland.lua ──────────────────────────────────────────────
def _expand(s, variables):
    def sub(m):
        name = m.group(1)
        if name in variables:
            return variables[name]
        return os.environ.get(name, m.group(0))
    # longest names first so $delowayConfigDir is not read as $delowayDir + "ConfigDir"
    for name in sorted(variables, key=len, reverse=True):
        s = s.replace("$" + name, variables[name])
    return re.sub(r"\$([A-Za-z_][A-Za-z0-9_]*)", sub, s)


def _strip_comment(line):
    # `##` is a literal '#'; a lone '#' starts a comment
    out, i = [], 0
    while i < len(line):
        if line[i] == "#":
            if line[i:i + 2] == "##":
                out.append("#")
                i += 2
                continue
            break
        out.append(line[i])
        i += 1
    return "".join(out).rstrip()


class _Converter:
    def __init__(self):
        self.vars = {"HOME": os.path.expanduser("~")}
        self.out = []
        self.errors = []
        self.rule_n = 0
        self.submap = None
        self.indent = ""

    def emit(self, s):
        self.out.append(self.indent + s)

    def file(self, path, depth=0):
        if depth > 8 or not os.path.isfile(path):
            self.emit(f"-- source not found: {path}")
            return
        self.emit(f"-- ▸ {path}")
        section = []
        with open(path, encoding="utf-8", errors="replace") as fh:
            for no, raw in enumerate(fh, 1):
                line = _strip_comment(raw).strip()
                if not line:
                    continue
                try:
                    self.line(line, section, path, depth)
                except Unsupported as e:
                    self.errors.append(f"{path}:{no}: {e}")
                    self.emit(f"-- skipped ({e}): {line}")

    def line(self, line, section, path, depth):
        if line == "}":
            if section:
                section.pop()
            return
        m = re.match(r"^([A-Za-z0-9_.:\-]+)(?:\[[^\]]*\])?\s*\{$", line)
        if m:
            section.append(m.group(1))
            return
        if line.startswith("$") and "=" in line:
            name, _, val = line[1:].partition("=")
            self.vars[name.strip()] = _expand(val.strip(), self.vars)
            return
        key, eq, value = line.partition("=")
        if not eq:
            return
        key, value = key.strip(), _expand(value.strip(), self.vars)
        full = ":".join(section + [key]) if section else key

        if key == "source":
            for p in sorted(__import__("glob").glob(os.path.expanduser(value))) or [os.path.expanduser(value)]:
                self.file(p, depth + 1)
            return
        if key == "submap":
            if self.submap is not None:
                self.indent = self.indent[:-4]
                self.emit("end)")
                self.submap = None
            if value != "reset":
                self.submap = value
                self.emit(f"hl.define_submap({luastr(value)}, function()")
                self.indent += "    "
            return
        if key == "bezier":
            f = [x.strip() for x in value.split(",")]
            self.emit(f"hl.curve({luastr(f[0])}, {{ type = \"bezier\", points = {{ {{{f[1]}, {f[2]}}}, {{{f[3]}, {f[4]}}} }} }})")
            return
        if key == "animation":
            f = [x.strip() for x in value.split(",")]
            t = {"leaf": luastr(f[0]), "enabled": "true" if (f[1] if len(f) > 1 else "1") in ("1", "true", "yes", "on") else "false"}
            if len(f) > 2:
                t["speed"] = _num(f[2])
            if len(f) > 3:
                t["bezier"] = luastr(f[3])
            if len(f) > 4 and f[4]:
                t["style"] = luastr(", ".join(f[4:]))
            self.emit(f"hl.animation({luatable(t)})")
            return
        if key == "gesture":
            f = [x.strip() for x in value.split(",")]
            t = {"fingers": f[0], "direction": luastr(f[1])}
            i = 2
            while i < len(f) and ":" in f[i] and f[i].split(":")[0] in ("mod", "scale"):
                k, _, v = f[i].partition(":")
                t["mods" if k == "mod" else "scale"] = luastr(v) if k == "mod" else _num(v)
                i += 1
            action = f[i] if i < len(f) else "workspace"
            if action == "dispatcher":
                # a gesture action is a plain Lua function, not a dispatcher object
                t["action"] = f"function() hl.dispatch({lua_dispatch(f[i + 1], ', '.join(f[i + 2:]))}) end"
            else:
                t["action"] = luastr(action)
                if i + 1 < len(f):
                    t["mode" if action in ("float", "fullscreen") else "workspace_name"] = luastr(f[i + 1])
            self.emit(f"hl.gesture({luatable(t)})")
            return
        if key == "workspace":
            f = [x.strip() for x in value.split(",")]
            t = {"workspace": luastr(f[0])}
            for rule in f[1:]:
                k, _, v = rule.partition(":")
                t[k.strip()] = luaval(v)
            self.emit(f"hl.workspace_rule({luatable(t)})")
            return
        if key in ("windowrule", "windowrulev2", "layerrule"):
            self.emit(self.rule(key, value))
            return
        if key == "exec-once":
            self.emit(f"hl.on(\"hyprland.start\", function() hl.exec_cmd({luastr(value)}) end)")
            return
        if key == "exec":
            self.emit(f"hl.exec_cmd({luastr(value)})")
            return
        if key in ("env", "monitor", "unbind") or key.startswith("bind"):
            self.emit(lua_keyword(key, value))
            return
        self.emit(f"hl.config({nest(full, luaval(value))})")

    def rule(self, kind, value):
        """`windowrule = float on, size 800 550, match:class ^(x)$` -> hl.window_rule({...})."""
        self.rule_n += 1
        match, effects = {}, {}
        for part in (p.strip() for p in re.split(r",\s*(?=[a-z_]+[: ])", value)):
            if part.startswith("match:"):
                k, _, v = part[6:].partition(" ")
                match[k] = luaval(v) if v in ("true", "false") else luastr(v.strip())
            elif part:
                k, _, v = part.partition(" ")
                v = v.strip()
                effects[k] = luaval(v) if v in ("on", "off", "true", "false") or re.fullmatch(r"-?\d+(\.\d+)?", v) else luastr(v)
        t = {"name": luastr(f"deloway-{self.rule_n}"), "match": luatable(match)}
        t.update(effects)
        fn = "hl.layer_rule" if kind == "layerrule" else "hl.window_rule"
        return f"{fn}({luatable(t)})"

    def finish(self):
        if self.submap is not None:
            self.indent = ""
            self.emit("end)")


def conf_to_lua(path):
    c = _Converter()
    c.out.append(f"-- Generated by DeloWay from {path} (scripts/deloway_hypr.py) — edits are overwritten.")
    c.file(path)
    c.finish()
    return "\n".join(c.out) + "\n", c.errors


def write_lua(src, dst):
    text, errors = conf_to_lua(src)
    tmp = f"{dst}.tmp.{os.getpid()}"
    with open(tmp, "w", encoding="utf-8") as fh:
        fh.write(text)
    os.replace(tmp, dst)
    for e in errors:
        print(f"conf2lua: {e}", file=sys.stderr)
    return errors


# ── CLI ─────────────────────────────────────────────────────────────────────────────
def main(argv):
    if not argv:
        print(__doc__)
        return 2
    cmd, rest = argv[0], argv[1:]
    inst = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE_OVERRIDE")
    if cmd == "mode":
        print("lua" if lua_mode() else "conf")
        return 0
    if cmd == "lua-dispatch":
        n, a = split_dispatch(" ".join(rest))
        print(lua_dispatch(n, a))
        return 0
    if cmd == "conf2lua":
        src = rest[0]
        dst = rest[1] if len(rest) > 1 else None
        if dst:
            return 1 if write_lua(src, dst) else 0
        text, errors = conf_to_lua(src)
        sys.stdout.write(text)
        for e in errors:
            print(f"conf2lua: {e}", file=sys.stderr)
        return 1 if errors else 0
    if cmd == "dispatch":
        rc, out = dispatch(" ".join(rest), inst)
    elif cmd == "keyword":
        rc, out = keyword(rest[0], " ".join(rest[1:]), inst)
    elif cmd == "batch":
        rc, out = batch(" ".join(rest), inst)
    elif cmd == "reload":
        rc, out = reload(inst)
    else:
        print(__doc__)
        return 2
    if out.strip() and out.strip() != "ok":
        print(out.strip(), file=sys.stderr)
    return rc


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
