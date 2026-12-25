"""Offline checks for candidate evidence, independent of native signing tools."""

import json
import os
import runpy
from pathlib import Path
import shutil
import sys
import tempfile
import unittest
from unittest.mock import patch
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "bin"))
import package_review as review


class CandidateTests(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.root = Path(scratch.name).resolve() / "Private – Montréal"
        self.root.mkdir()

    def stage(self, mac=False):
        notices = self.root / ("a-sports-app.app/Contents/Resources/licenses" if mac else review.LICENSES)
        notices.mkdir(parents=True)
        for source in [ROOT / "LICENSE", ROOT / "assets/README.md", ROOT / "scores/Sportray-LICENSE.txt",
                       *(ROOT / "audio/licenses").glob("*.txt"), *(ROOT / "share/licenses").glob("*.txt")]:
            shutil.copyfile(source, notices / source.name)
        template = (ROOT / "share/Qt.txt.in").read_text(encoding="utf-8")
        (notices / "Qt.txt").write_text(template.replace("@PROJECT_VERSION@", "1.2.3")
                                      .replace("@Qt6_VERSION@", "6.12.1"), encoding="utf-8")
        return notices

    def test_mac_layout_and_damaged_notice(self):
        notices = self.stage(mac=True)
        self.assertEqual(review.check_notices(self.root, mac=True), ("1.2.3", "6.12.1"))
        (notices / "miniaudio.txt").write_text("Incomplete", encoding="utf-8")
        with self.assertRaisesRegex(SystemExit, "miniaudio"):
            review.check_notices(self.root, mac=True)

    def test_station_source_matches(self):
        audit = runpy.run_path(str(ROOT / "tools/media-review/inventory.py"))["station_sources"]
        stations = json.loads((ROOT / "audio/stations.json").read_bytes())
        folder = ROOT / "assets/stations"
        logos = {p.name for p in folder.iterdir() if p.suffix != ".md"}
        credits = (folder / "SOURCES.md").read_text(encoding="utf-8")
        rows = audit(stations, logos, credits)
        self.assertNotIn("radio.svg", logos)
        for station in stations:
            name = Path(station["artwork"]).name
            if not name.endswith(".svg"):
                continue
            station_id = station["id"]
            page = station["websiteUrl"]
            self.assertIn((station_id, station_id + ".svg", "original", page, ""), rows)
            tile = ET.parse(folder / name)
            title = tile.findtext("{*}title")
            call, band = station_id.upper().split("-")
            if station_id == "kfan-plus":
                self.assertEqual(title, "KFAN Plus 96.7 FM")
            elif station_id == "tsn-1200":
                self.assertEqual(title, "TSN 1200 AM")
            elif station_id in {"ducks-stream", "sharks-audio"}:
                self.assertEqual(title, station["name"])
            elif band.startswith("HD"):
                self.assertEqual(title, f"{call} {band}")
            else:
                frequency = r"[0-9]{2,3}\.[0-9]" if band == "FM" else r"[0-9]{3,4}"
                self.assertRegex(title, rf"^{call} {frequency} {band}$")
            self.assertIn(f"[{title}]({page})", credits)
            self.assertEqual(tile.find("{*}rect").get("fill"), station["artworkBackground"])
        with self.assertRaises(SystemExit):
            audit(stations, logos, credits.replace("Original station tile", "Unknown", 1))
        self.assertEqual([row[0] for row in rows], sorted(s["id"] for s in stations))
        with self.assertRaisesRegex(SystemExit, "Duplicate station ID"):
            audit(stations + stations[:1], logos, credits)
        with self.assertRaises(SystemExit):
            audit(stations, logos, credits.replace("Same ESPN New York wordmark", "Unknown"))
        with self.assertRaises(SystemExit):
            audit(stations, logos, credits.replace("wcky-am.svg", "radio.svg"))
        # A simple filename inventory would still pass with swapped artwork.
        stations[0]["artwork"], stations[1]["artwork"] = stations[1]["artwork"], stations[0]["artwork"]
        with self.assertRaises(SystemExit):
            audit(stations, logos, credits)

    def test_appimage_runtime_notices(self):
        notices = self.stage()
        self.assertEqual(review.check_notices(self.root), ("1.2.3", "6.12.1"))
        with self.assertRaisesRegex(SystemExit, "notice"):
            review.check_notices(self.root, appimage=True)
        for path in review.RUNTIME.glob("*.txt"):
            shutil.copyfile(path, notices / path.name)
        review.check_notices(self.root, appimage=True)
        for name in ("musl.txt", "mimalloc.txt"):
            (notices / name).write_text("Incomplete", encoding="utf-8")
            with self.assertRaisesRegex(SystemExit, name):
                review.check_notices(self.root, appimage=True)
            shutil.copyfile(review.RUNTIME / name, notices / name)
        (notices / "Qt.txt").write_text("A Sports App 1.2.3 uses Qt 6.12.1\n", encoding="utf-8")
        with self.assertRaisesRegex(SystemExit, "Modified Qt"):
            review.check_notices(self.root, appimage=True)

    @unittest.skipIf(os.name == "nt", "Creating Windows symlinks can require elevated privileges")
    def test_framework_links(self):
        (self.root / "A").mkdir()
        (self.root / "A/library").write_bytes(b"library")
        (self.root / "Current").symlink_to("A")
        alias = self.root.parent / "alias"
        alias.symlink_to(self.root, target_is_directory=True)
        inventory = review.inventory(alias)
        self.assertEqual(inventory["Current"], {"link": "A"})
        self.assertEqual(inventory["A/library"]["bytes"], 7)
        (self.root / "Outside").symlink_to("..")
        with self.assertRaisesRegex(SystemExit, "Nonportable"):
            review.inventory(self.root)

    @patch("package_review.subprocess.check_output")
    def test_audio_rejects_unreviewed_versions_and_replacements(self, output):
        output.return_value = "helper: go1.27.4\n\tdep\texample.test/codec\tv0.2.0\th1:example\n"
        with self.assertRaisesRegex(SystemExit, "audio module versions"):
            review.audio_info("helper")
        output.return_value += "\t=>\t../modified\t(devel)\n"
        with self.assertRaisesRegex(SystemExit, "replaced"):
            review.audio_info("helper")


if __name__ == "__main__":
    unittest.main()
