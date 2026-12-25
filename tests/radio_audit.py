"""Exercise the offline radio coverage report with fixed UTC dates and saved check output."""

from datetime import date
from pathlib import Path
import shutil
import subprocess
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from radio_audit import audit


class RadioAuditTests(unittest.TestCase):
    def setUp(self):
        self.catalog = [{"id": "radio", "artwork": "assets/radio.svg", "streamUrl": "https://private"},
                        {"id": "news", "artwork": "assets/news.png"}]
        self.data = {
            "picker": {"nhl": {"nhl:3": "NYR", "nhl:29": "CBJ"}, "college-football": {}},
            "teams": {"nhl:3": "radio", "college-football:999": "news"},
            "aliases": 2, "broken": [], "dated": []
        }

    def report(self, checks=None):
        return audit(self.catalog, self.data, {"news.png", "radio.svg"}, date(2026, 12, 24), checks)

    def test_picker_and_live_only_teams(self):
        report, failed = self.report()
        self.assertFalse(failed)
        self.assertIn("2 bundled stations, 2 usual team assignments, 2 aliases", report)
        self.assertIn("nhl | 1 | 1/2 | CBJ", report)
        self.assertIn("college-football | 1 | 0/0 | none", report)
        self.assertIn("Generic artwork (1): radio", report)
        self.assertNotIn("private", report)

    def test_broken_references(self):
        self.catalog.append({"id": "news", "artwork": "assets/missing.png"})
        self.data["teams"].update({"nhl:3": "gone", "nhl:99": "news", "fake:9": "news"})
        self.data["broken"] = ["alias MISSING"]
        report, failed = self.report()
        self.assertTrue(failed)
        self.assertIn("Broken mappings or assets: 6", report)
        for problem in ["duplicate station news", "missing artwork news", "alias MISSING",
                        "team nhl:3", "team nhl:99", "team fake:9", "nhl | 0 | 0/2 | CBJ NYR"]:
            self.assertIn(problem, report)

    def test_utc_window_and_alternates(self):
        self.data["dated"] = [
            {"team": "nhl:3", "utc": "2026-12-23T23:59:59Z", "bundled": True},
            {"team": "nhl:29", "utc": "2026-12-24T00:00Z", "bundled": False},
            {"team": "nhl:29", "utc": "2027-01-22T23:59:59Z", "bundled": True},
            {"team": "college-football:999", "utc": "2027-01-23T00:00Z", "bundled": True},
        ]
        report, failed = self.report()
        self.assertFalse(failed)
        self.assertIn("nhl:3 | 1 | 1 | 0 | 0 | 2026-12-23 | expired", report)
        self.assertIn("nhl:29 | 2 | 0 | 2 | 1 | 2027-01-22 | expiring", report)
        self.assertIn("college-football:999 | 1 | 0 | 0 | 0 | 2027-01-23 | current", report)

    def test_stream_output(self):
        results = ["radio timeout", "news\trestricted", "radio ok", "custom ok", "news https://private",
                   "news unavailable extra", "{'ok': 99, 'private': 100}"]
        report, failed = self.report(results)
        self.assertFalse(failed)
        self.assertIn("2/2 bundled stations", report)
        self.assertIn("ok: 1", report)
        self.assertIn("restricted: 1 news", report)
        for value in ["timeout", "custom", "private", "https", "unavailable", "99,"]:
            self.assertNotIn(value, report)
        with self.assertRaises(ValueError):
            self.report(["private timeout", "radio unexpected"])

    @unittest.skipUnless(shutil.which("node"), "Node.js required for bundled QML catalogs")
    def test_offline_catalog(self):
        command = [sys.executable, "-B", ROOT / "tools/radio_audit.py", "--as-of", "2100-01-01"]
        result = subprocess.run(command, cwd=ROOT / "tests", capture_output=True, text=True, timeout=30)
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn("Broken mappings or assets: 0", result.stdout)
        self.assertIn("Stream reachability: not checked", result.stdout)
        self.assertIn("nba:28 |", result.stdout)
        self.assertIn("nhl:29 |", result.stdout)
        self.assertIn("mens-college-basketball:", result.stdout)
        self.assertIn("expired", result.stdout)
        self.assertNotIn("://", result.stdout)


if __name__ == "__main__":
    unittest.main()
