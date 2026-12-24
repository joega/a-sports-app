"""Exercise the desktop soak checks without Sway, D-Bus or real-time waits."""
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import benchmark_desktop as bench


class SoakTests(unittest.TestCase):
    def setUp(self):
        self.status = "Playing"
        self.position = 1_000_000
        self.requests = 1
        self.visible = False
        self.windows = []

    def Get(self, interface, key, timeout):
        return {"PlaybackStatus": self.status, "Position": self.position}[key]

    def Play(self, timeout):
        if self.status == "Stopped":
            self.requests += 1
            self.position = 1_000_000
        self.status = "Playing"

    def Pause(self, timeout):
        self.status = "Paused"

    def Stop(self, timeout):
        self.status = "Stopped"
        self.position = 0

    def workspace(self, command):
        self.visible = command == "workspace 1"

    def exercise(self, fault=None):
        def measure(pid, name, phase, seconds, cycle):
            self.windows.append((phase, self.visible, self.requests))
            if self.status == "Playing" and fault != "stall":
                self.position += seconds * 1_000_000
            if fault == "drift" and self.status == "Paused":
                self.position += 1
            if fault == "reconnect":
                self.requests += 1

        with patch.object(bench, "measure", measure), patch.object(bench.time, "sleep"), \
                patch.object(bench, "emit"), patch.object(bench, "wait", lambda check: self.assertTrue(check())):
            bench.soak(123, self, self, self.workspace, lambda: self.visible, self, 2, 5)

    def test_one_stream_per_cycle(self):
        self.exercise()
        self.assertEqual(self.windows, [
            (phase, phase != "background", cycle)
            for cycle in (1, 2) for phase in ("background", "paused", "resumed", "stopped")
        ])

    def test_rejects_stall(self):
        with self.assertRaisesRegex(RuntimeError, "stalled"):
            self.exercise("stall")

    def test_rejects_pause_drift(self):
        with self.assertRaisesRegex(RuntimeError, "moved"):
            self.exercise("drift")

    def test_rejects_unexpected_reconnect(self):
        with self.assertRaisesRegex(RuntimeError, "reconnect"):
            self.exercise("reconnect")


if __name__ == "__main__":
    unittest.main()
