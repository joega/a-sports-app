"""Exercise the local comparison CLI without a window, screenshot fixtures or Pillow."""

from html.parser import HTMLParser
import json
from pathlib import Path
import struct
import subprocess
import sys
import tempfile
import unittest
from urllib.parse import unquote
import zlib

TOOL = Path(sys.argv.pop(1)).resolve()


def png(path, pixels, level=6):
    """Write one row of RGBA pixels."""
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    header = struct.pack(">IIBBBBB", len(pixels), 1, 8, 6, 0, 0, 0)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
                     + chunk(b"IDAT", zlib.compress(b"\0" + b"".join(pixels), level)) + chunk(b"IEND", b""))


class Previews(HTMLParser):
    def __init__(self):
        super().__init__()
        self.paths = []

    def handle_starttag(self, tag, attrs):
        if tag == "img":
            self.paths.append(unquote(dict(attrs)["src"]))


class ScreenshotDiff(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        # Windows may return a short path for TEMP while gallery links resolve to long names.
        self.root = Path(folder.name).resolve()
        self.before = self.root / "before"
        self.after = self.root / "after"
        self.before.mkdir()
        self.after.mkdir()
        self.black = bytes.fromhex("000000ff")

    def compare(self, directory, code, *options):
        output = self.root / directory
        run = subprocess.run([TOOL, *options, self.before, self.after, output], capture_output=True, text=True)
        self.assertEqual(run.returncode, code, run.stdout + run.stderr)
        return output

    def test_pixels(self):
        name = "scale-1.25/edge #1 & 2.png"
        png(self.before / name, [self.black] * 3)
        png(self.after / name, [self.black, bytes.fromhex("000000fe"), self.black])
        png(self.before / "same.png", [self.black] * 3, 0)
        png(self.after / "same.png", [self.black] * 3, 9)
        output = self.compare("report", 0)
        same, changed = json.loads((output / "report.json").read_text(encoding="utf-8"))
        self.assertEqual(same["status"], "identical")
        self.assertEqual(changed["pixels"], 1)
        self.assertEqual(changed["bounds"], [1, 0, 1, 1])
        previews = Previews()
        previews.feed((output / "index.html").read_text(encoding="utf-8"))
        self.assertEqual([(output / path).resolve() for path in previews.paths],
                         [self.before / name, self.after / name, output / changed["mask"]])
        self.assertTrue((output / changed["mask"]).is_file())
        self.compare("strict", 1, "--strict")
        self.compare("report", 2)  # No accidental overwrite.

    def test_incomplete(self):
        self.compare("empty", 2)
        for name in ["bad", "missing", "resized"]:
            png(self.before / (name + ".png"), [self.black])
        (self.after / "bad.png").write_bytes(b"invalid")
        png(self.after / "resized.png", [self.black] * 2)
        png(self.after / "added.png", [self.black])
        output = self.compare("report", 2)
        records = json.loads((output / "report.json").read_text(encoding="utf-8"))
        self.assertEqual({item["file"]: item["status"] for item in records},
                         {"bad.png": "unreadable", "missing.png": "missing",
                          "resized.png": "resized", "added.png": "added"})
        self.assertEqual(list(output.glob("*.png")), [])
        self.compare("before/nested", 2)


if __name__ == "__main__":
    unittest.main()
