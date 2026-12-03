"""Tests for the Python helpers in scripts/. Standard library only:

    python3 -m unittest discover -s tests
"""
import importlib.util
import io
import json
import os
import sys
import tarfile
import tempfile
import unittest

SCRIPTS = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "scripts")


def load(name, env=None):
    """Import scripts/<name>.py fresh, with `env` applied first (module constants read it)."""
    saved = {k: os.environ.get(k) for k in (env or {})}
    os.environ.update(env or {})
    try:
        spec = importlib.util.spec_from_file_location(name.replace("-", "_"), os.path.join(SCRIPTS, name + ".py"))
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        return mod
    finally:
        for k, v in saved.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v


class ProfileTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = self.tmp.name

    def tearDown(self):
        self.tmp.cleanup()

    def sandbox(self, name):
        base = os.path.join(self.root, name)
        env = {"XDG_CONFIG_HOME": base + "/config", "XDG_STATE_HOME": base + "/state",
               "XDG_DATA_HOME": base + "/data"}
        return load("deloway-profile", env), base

    def write(self, path, text):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8") as f:
            f.write(text)

    def test_round_trip_with_wallpaper(self):
        src, base = self.sandbox("src")
        wp = os.path.join(self.root, "pics", "mine.jpg")
        self.write(wp, "image")
        self.write(base + "/config/deloway/deloway.json", json.dumps({"theme": {"wallpaper": wp}, "x": 1}))
        self.write(base + "/state/deloway/timekeeper.json", '{"alarms": []}')
        self.write(base + "/config/deloway/spotify-token", "SECRET")
        out = os.path.join(self.root, "p.deloway-profile")
        res = src.export(out)
        self.assertTrue(res["success"])
        with tarfile.open(out) as tar:
            names = tar.getnames()
        self.assertIn("wallpaper/mine.jpg", names)
        self.assertFalse(any("spotify" in n for n in names), "secrets must never be exported")

        dst, base2 = self.sandbox("dst")
        res = dst.import_profile(out)
        self.assertTrue(res["success"], res)
        with open(base2 + "/config/deloway/deloway.json") as f:
            cfg = json.load(f)
        self.assertEqual(cfg["x"], 1)
        self.assertEqual(cfg["theme"]["wallpaper"], base2 + "/data/deloway/wallpapers/mine.jpg")
        self.assertTrue(os.path.isfile(base2 + "/state/deloway/timekeeper.json"))
        self.assertTrue(os.path.isfile(res["backup"]), "import keeps an undo copy")

    def evil_profile(self, members):
        path = os.path.join(self.root, "evil.deloway-profile")
        with tarfile.open(path, "w:gz") as tar:
            for name, data in members:
                info = tarfile.TarInfo(name)
                info.size = len(data)
                tar.addfile(info, io.BytesIO(data))
        return path

    def test_rejects_path_traversal(self):
        mod, base = self.sandbox("dst")
        path = self.evil_profile([("manifest.json", b'{"format": 1}'),
                                  ("../../escaped", b"x"),
                                  ("config/../../escaped2", b"x"),
                                  ("wallpaper/../escaped3", b"x"),
                                  ("config/deloway.json", b'{"ok": true}')])
        res = mod.import_profile(path)
        self.assertTrue(res["success"])
        self.assertEqual(res["files"], ["config/deloway.json"])
        for root, _dirs, files in os.walk(self.root):
            self.assertFalse(any(f.startswith("escaped") for f in files), root)

    def test_rejects_non_profile_and_newer_format(self):
        mod, _ = self.sandbox("dst")
        self.assertFalse(mod.import_profile(self.evil_profile([("x", b"y")]))["success"])
        self.assertFalse(mod.import_profile(self.evil_profile([("manifest.json", b'{"format": 99}')]))["success"])
        bogus = os.path.join(self.root, "bogus.deloway-profile")
        self.write(bogus, "not a tarball")
        self.assertFalse(mod.import_profile(bogus)["success"])


class NetworkSecretTests(unittest.TestCase):
    def setUp(self):
        self.mod = load("deloway-network")
        self.argv = sys.argv

    def tearDown(self):
        sys.argv = self.argv
        os.environ.pop("DELOWAY_SECRET", None)

    def test_env_wins_and_is_not_inherited(self):
        os.environ["DELOWAY_SECRET"] = "from-env"
        sys.argv = ["x", "connect", "ssid", "from-argv"]
        self.assertEqual(self.mod.secret_arg(3), "from-env")
        self.assertNotIn("DELOWAY_SECRET", os.environ, "nmcli children must not inherit it")

    def test_argv_fallback_and_missing(self):
        sys.argv = ["x", "connect", "ssid", "from-argv"]
        self.assertEqual(self.mod.secret_arg(3), "from-argv")
        sys.argv = ["x", "connect", "ssid"]
        self.assertIsNone(self.mod.secret_arg(3))


if __name__ == "__main__":
    unittest.main()
