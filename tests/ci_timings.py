"""Check failure ordering, skips and exclusion of raw diagnostics."""
from pathlib import Path
import sys
import unittest
import xml.etree.ElementTree as ET

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from ci_timings import summary


class TimingTests(unittest.TestCase):
    def test_summary(self):
        table = summary(ET.fromstring("""
        <testsuite>
            <testcase name="live_scores" status="run" time="12.9"/>
            <testcase name="live_audio" status="fail" time="1.23">
                <failure message="secret"/><system-out>personal path</system-out>
            </testcase>
            <testcase name="live_scores_market_scenes" status="run" time="27.009"/>
            <testcase name="user | data" status="notrun" time="0"><skipped/></testcase>
        </testsuite>"""))
        self.assertIn("`live_audio` | Failed | 1.23", table)
        self.assertIn("`unnamed` | Skipped | 0.00", table)
        self.assertLess(table.index("live_audio"), table.index("live_scores_market_scenes"))
        self.assertLess(table.index("live_scores_market_scenes"), table.index("`live_scores`"))
        self.assertNotIn("secret", table)
        self.assertNotIn("personal", table)
        self.assertNotIn("user", table)

    def test_missing_results(self):
        with self.assertRaises(ValueError):
            summary(ET.fromstring("<testsuite/>"))


if __name__ == "__main__":
    unittest.main()
