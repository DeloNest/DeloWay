"""scripts/deloway_hypr.py: classic Hyprland syntax → Lua (Hyprland 0.57+).

Every output here was checked with `Hyprland --verify-config` 0.57.2; keep these in step
with the API if a later Hyprland renames something. Set HYPRLAND_BIN to a 0.57+ binary to
verify the real config file too (skipped otherwise)."""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "scripts"))
import deloway_hypr as d  # noqa: E402


def lua(line):
    return d.lua_dispatch(*d.split_dispatch(line))


class Dispatch(unittest.TestCase):
    def test_common(self):
        self.assertEqual(lua("workspace 3"), 'hl.dsp.focus({ workspace = "3" })')
        self.assertEqual(lua("movetoworkspacesilent 9,address:0x1"),
                         'hl.dsp.window.move({ workspace = "9", window = "address:0x1", follow = false })')
        self.assertEqual(lua("exec foo 'a\"b'"), 'hl.dsp.exec_cmd("foo \'a\\"b\'")')
        self.assertEqual(lua("submap reset"), 'hl.dsp.submap("reset")')
        self.assertEqual(lua("fullscreen 1"), 'hl.dsp.window.fullscreen({ mode = "maximized" })')
        self.assertEqual(lua("killactive"), "hl.dsp.window.close()")

    def test_unknown_is_refused(self):
        with self.assertRaises(d.Unsupported):
            lua("bogusdispatcher 1")


class Keywords(unittest.TestCase):
    def test_config_paths(self):
        self.assertEqual(d.lua_keyword("input:touchpad:tap-to-click", "1"),
                         "hl.config({ input = { touchpad = { tap_to_click = 1 } } })")
        self.assertEqual(d.lua_keyword("env", "LANGUAGE,ar:en"), 'hl.env("LANGUAGE", "ar:en")')

    def test_binds(self):
        self.assertEqual(d.lua_keyword("bindid", "SUPER, SUPER_L, Start menu, global, quickshell:s"),
                         'hl.bind("SUPER + SUPER_L", hl.dsp.global("quickshell:s"), '
                         '{ description = "Start menu", ignore_mods = true })')
        self.assertEqual(d.lua_keyword("unbind", "SUPER SHIFT,A"), 'hl.unbind("SUPER + SHIFT + A")')


class WholeConfig(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        src = open(os.path.join(ROOT, "config", "hyprland.conf"), encoding="utf-8").read()
        self.conf = os.path.join(self.tmp, "hyprland.conf")
        with open(self.conf, "w", encoding="utf-8") as f:
            f.write(src.replace("$delowayDir = $HOME/Projects/Deloway", f"$delowayDir = {ROOT}"))

    def tearDown(self):
        shutil.rmtree(self.tmp)

    def test_converts_without_skips(self):
        text, errors = d.conf_to_lua(self.conf)
        self.assertEqual(errors, [])
        self.assertNotIn("source not found", text.replace("hypr-theme.conf", ""))
        if shutil.which("luac"):
            out = os.path.join(self.tmp, "h.lua")
            open(out, "w").write(text)
            subprocess.run(["luac", "-p", out], check=True)

    def test_verify_with_hyprland(self):
        hb = os.environ.get("HYPRLAND_BIN")
        if not hb:
            self.skipTest("HYPRLAND_BIN not set")
        out = os.path.join(self.tmp, "h.lua")
        d.write_lua(self.conf, out)
        r = subprocess.run([hb, "--verify-config", "-c", out], capture_output=True, text=True, timeout=60)
        self.assertIn("config ok", r.stdout + r.stderr)


if __name__ == "__main__":
    unittest.main()
