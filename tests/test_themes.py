"""Tests for the theme data (shell/theme) and the system theme engine helpers.

    python3 -m unittest discover -s tests
"""
import importlib.util
import json
import os
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent.parent / "scripts"
sys.path.insert(0, str(SCRIPTS))

import deloway_themes as dt  # noqa: E402
import deloway_theme_backup as backup  # noqa: E402


def load_apply():
    spec = importlib.util.spec_from_file_location("deloway_theme_apply", SCRIPTS / "deloway-theme-apply.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


class ThemeDataTests(unittest.TestCase):
    def test_every_theme_file_is_valid(self):
        for tid in dt.all_ids():
            with self.subTest(theme=tid):
                self.assertEqual(dt.validate(tid, dt.load_raw(tid)), [])

    def test_builtins_and_default(self):
        self.assertEqual(dt.builtin_ids(), ["dark", "glass", "light"])
        self.assertIn(dt.default_theme(), dt.builtin_ids())

    def test_pack_theme_needs_the_pack(self):
        pack = dt.pack_ids()
        self.assertTrue(pack, "the More themes pack ships at least one theme")
        self.assertEqual(dt.resolve_id(pack[0], True), pack[0])
        self.assertEqual(dt.resolve_id(pack[0], False), dt.default_theme())
        self.assertEqual(dt.resolve_id("no-such-theme", True), dt.default_theme())
        self.assertEqual(dt.resolve_id("../etc/passwd", True), dt.default_theme())
        self.assertEqual(dt.resolve_id("glass", False), "glass")

    def test_builtins_have_no_accent(self):
        for tid in dt.builtin_ids():
            t = dt.load(tid)
            self.assertIsNone(t.get("accent"))
            self.assertEqual(t["window"]["activeBorder"], t["inverse"]["bg"])
            self.assertEqual(t["gtk"]["accent_bg"], t["inverse"]["bg"])

    def test_pack_accent_reaches_only_functional_slots(self):
        for tid in dt.pack_ids():
            t = dt.load(tid)
            acc = t["accent"]["color"]
            with self.subTest(theme=tid):
                self.assertEqual(t["shell"]["accent"], acc)
                self.assertEqual(t["window"]["activeBorder"], acc)
                # never used for text or surfaces of the shell
                self.assertNotIn(acc, [t["shell"][k] for k in ("surface", "text", "textBody", "textMeta", "ink")])
                self.assertNotIn(acc, [t["colors"][k] for k in ("background", "text", "textSecondary", "surface")])

    def test_dark_tokens_match_the_monochrome_identity(self):
        t = dt.load("dark")
        self.assertEqual(t["colors"]["background"], "#000000")
        self.assertEqual(t["colors"]["text"], "#ffffff")
        self.assertEqual(t["shell"]["inverse"], "#ffffff")
        self.assertEqual(t["shell"]["onInverse"], "#000000")
        g = dt.load("glass")
        self.assertTrue(g["isGlass"])
        self.assertEqual(g["shell"]["capsuleAlpha"], 0.55)
        self.assertEqual(g["terminal"]["background_opacity"], 0.85)
        self.assertFalse(dt.load("light")["isDark"])

    def test_js_mirror_derives_the_same_sections(self):
        js = (dt.THEME_DIR / "ThemeData.js").read_text(encoding="utf-8")
        for name in dt.SECTIONS:
            self.assertIn(f'"{name}"', js)


class EngineTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.env = {k: os.environ.get(k) for k in ("XDG_DATA_HOME", "XDG_STATE_HOME", "XDG_CONFIG_HOME")}
        os.environ["XDG_DATA_HOME"] = str(self.root / "data")
        os.environ["XDG_STATE_HOME"] = str(self.root / "state")
        os.environ["XDG_CONFIG_HOME"] = str(self.root / "config")
        backup.ACTIVE = False
        backup._manifest = None
        self.ap = load_apply()

    def tearDown(self):
        for k, v in self.env.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v
        backup.ACTIVE = False
        backup._manifest = None
        self.tmp.cleanup()

    def test_kitty_theme_has_all_colours(self):
        text = self.ap.build_kitty_theme(dt.load("glass"))
        self.assertIn("background_opacity 0.85", text)
        for i in range(16):
            self.assertRegex(text, rf"(?m)^color{i}\s+#[0-9a-f]{{6}}$")
        self.assertIn("background_opacity 1.00", self.ap.build_kitty_theme(dt.load("dark")))

    def test_backup_and_revert_restore_exactly(self):
        mine = self.root / "config" / "gtk-3.0" / "settings.ini"
        mine.parent.mkdir(parents=True)
        mine.write_text("[Settings]\ngtk-theme-name=Adwaita\n")
        created = self.root / "data" / "themes" / "DeloWay-Dark" / "index.theme"
        backup.activate()
        self.ap.atomic_write_if_changed(mine, "[Settings]\ngtk-theme-name=DeloWay-Dark\n")
        self.ap.atomic_write_if_changed(mine, "[Settings]\ngtk-theme-name=DeloWay-Light\n")
        self.ap.atomic_write_if_changed(created, "[Desktop Entry]\n")
        self.assertTrue(created.exists())
        backup._manifest = None
        self.assertEqual(backup.revert(), 0)
        self.assertEqual(mine.read_text(), "[Settings]\ngtk-theme-name=Adwaita\n")
        self.assertFalse(created.exists())
        self.assertFalse(backup.state_dir().exists())

    def test_nothing_is_recorded_unless_active(self):
        f = self.root / "config" / "x.conf"
        self.ap.atomic_write_if_changed(f, "a")
        self.assertFalse(backup.exists())

    def test_prune_removes_only_inactive_pack_outputs(self):
        pack = dt.pack_ids()[0]
        theme = dt.load(pack)
        themes = self.root / "data" / "themes"
        backup.activate()
        self.ap.write_gtk3_themes({"small": 6, "medium": 10, "large": 14}, [dt.load("dark"), theme])
        foreign = themes / "DeloWay-mine"
        foreign.mkdir()
        (foreign / "index.theme").write_text("[Desktop Entry]\nName=mine\n")
        self.ap.prune_pack_outputs(self.root / "config", {"dark"})
        self.assertFalse((themes / f"DeloWay-{pack}").exists())
        self.assertTrue((themes / "DeloWay-Dark").exists())
        self.assertTrue(foreign.exists(), "a folder DeloWay did not make is never removed")

    def test_revert_removes_a_pack_theme_pruned_in_between(self):
        pack = dt.pack_ids()[0]
        themes = self.root / "data" / "themes"
        backup.activate()
        self.ap.write_gtk3_themes({"small": 6, "medium": 10, "large": 14}, [dt.load(pack)])
        self.ap.prune_pack_outputs(self.root / "config", set())
        self.ap.write_gtk3_themes({"small": 6, "medium": 10, "large": 14}, [dt.load(pack)])
        backup._manifest = None
        self.assertEqual(backup.revert(), 0)
        self.assertFalse((themes / f"DeloWay-{pack}").exists())

    def test_session_pids_ignore_other_homes(self):
        saved = os.environ.get("HOME")
        os.environ["HOME"] = str(self.root)
        try:
            self.assertEqual(self.ap.session_pids("python3"), [])
        finally:
            os.environ["HOME"] = saved


if __name__ == "__main__":
    unittest.main()
