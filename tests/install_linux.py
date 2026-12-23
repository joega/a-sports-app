"""Exercise a private launcher without touching the user's install or DVR."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.dont_write_bytecode = True
sys.path.insert(0, str(ROOT / "bin"))
from package_review import checksum, inventory


class InstallTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.work = Path(tmp.name)
        self.home = self.work / "Home Montréal's files"
        self.data = self.home / "custom data"
        self.launch = self.home / ".local/bin/a-sports-app"
        self.entry = self.data / "applications/a-sports-app.desktop"
        self.root = self.home / ".local/opt/a-sports-app"
        self.env = dict(os.environ, HOME=str(self.home), XDG_DATA_HOME=str(self.data))

    def package(self, version):
        tree = self.work / version
        (tree / "usr/bin").mkdir(parents=True)
        for path in ["AppRun", "usr/bin/a-sports-app", "usr/bin/a-sports-audio"]:
            (tree / path).write_text(f'#!/bin/sh\necho {version} "$@"\n')
            (tree / path).chmod(0o755)
        (tree / "a-sports-app.png").touch()
        entry = (ROOT / "share/a-sports-app.desktop.in").read_text()
        (tree / "a-sports-app.desktop").write_text(entry.replace("@PROJECT_VERSION@", version))
        image = tree.with_suffix(".AppImage")
        image.write_text(f'#!/bin/sh\ntest "$1" = --appimage-extract && cp -R "$(dirname "$0")/{version}" squashfs-root\n')
        image.chmod(0o755)
        report = dict(format=1, files=inventory(tree), archive=image.name, sha256=checksum(image))
        Path(str(image) + ".inventory.json").write_text(json.dumps(report))
        return image

    def switch(self, image=None, success=True):
        args = ["--install", image] if image else ["--rollback"]
        result = subprocess.run([sys.executable, ROOT / "tools/install_linux.py", *args],
                                env=self.env, capture_output=True, text=True)
        self.assertEqual(result.returncode == 0, success, result.stderr)
        return result.stderr

    def test_upgrade_and_rollback(self):
        self.switch(success=False)
        a, b = self.package("first"), self.package("second")
        self.switch(a)
        entry = self.entry.read_text()
        self.assertIn(f'Exec="{self.launch}" --mode live', entry)
        self.switch(b)
        self.switch(b)
        self.assertEqual(self.entry.read_text(), entry)
        self.assertEqual(subprocess.check_output([self.launch, "test"], text=True), "second test\n")
        self.switch()
        self.assertEqual(subprocess.check_output([self.launch], text=True), "first\n")
        self.assertFalse((self.data / "a-sports-app").exists())
        (self.root / "previous/AppRun").write_text("modified")
        self.assertIn("inventory", self.switch(success=False))
        self.assertEqual(subprocess.check_output([self.launch], text=True), "first\n")

    def test_reject_damage_and_preserve_user_files(self):
        a = self.package("first")
        self.launch.parent.mkdir(parents=True)
        self.launch.write_text("custom launcher")
        self.assertIn("Will not replace", self.switch(a, False))
        self.assertEqual(self.launch.read_text(), "custom launcher")
        self.assertFalse(self.entry.exists())
        a.write_text("damaged")
        self.assertIn("inventory", self.switch(a, False))
        self.assertFalse((self.root / "current").exists())


if __name__ == "__main__":
    unittest.main()
