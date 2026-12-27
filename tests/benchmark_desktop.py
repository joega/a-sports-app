"""Exercise the desktop soak checks without Sway, D-Bus or real-time waits."""
import datetime as dt
from io import StringIO
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import benchmark_desktop as bench
import benchmark_interactions as interactions
import endurance_desktop as endurance


class EnduranceTests(unittest.TestCase):
    @unittest.skipUnless(sys.platform.startswith("linux"), "Linux CPU topology")
    def test_cpu_pair_requires_siblings_within_affinity(self):
        with patch.object(interactions.os, "sched_getaffinity", return_value={0, 1, 2}), \
                patch.object(interactions.shutil, "which", return_value="/usr/bin/taskset"), \
                patch.object(Path, "read_text", side_effect=["0-1", "0-1", "0-1", "2-3"]):
            interactions.check_cpu_pair(0, 1)
            for pair in [(1, 1), (2, 3), (1, 2)]:
                with self.subTest(pair=pair), self.assertRaises(ValueError):
                    interactions.check_cpu_pair(*pair)

    def test_extra_cpu_contention_requires_a_bounded_playback_run(self):
        for options, expected in [
                ([], "requires --cpu-pair"),
                (["--cpu-pair", "0", "1"], "requires --playback"),
                (["--cpu-pair", "0", "1", "--playback", "rewind", "--score-seconds", "61"], "at most 60")]:
            with self.subTest(options=options), patch.object(sys, "stderr", new_callable=StringIO) as err, \
                    patch.object(sys, "argv", ["benchmark", "build", "--share-gui-cpu", *options]):
                with self.assertRaises(SystemExit) as exc:
                    interactions.main()
                self.assertEqual(exc.exception.code, 2)
                self.assertIn(expected, err.getvalue())

    def test_switch_rates_ignore_thread_churn(self):
        before = {"1": (200, 10), "2": (50, 10), "3": (90, 5)}
        after = {"1": (205, 12), "2": (1, 1), "4": (500, 10)}
        self.assertEqual(bench.switch_rates(before, after, 2), dict(
            sampled_threads=1, unmatched_threads=3, voluntary_per_sec=2.5, involuntary_per_sec=1.0))
        self.assertIsNone(bench.switch_rates({}, after, 1)["voluntary_per_sec"])

    def test_station_loop_matches_decoded_duration(self):
        # Exercise the sender's deadlines at two tagged joins without waiting
        # in real time. The standalone decode yields 2,049,408 frames at 32 kHz.
        station = Mock(audio=bench.Station.audio, tag_bytes=bench.Station.tag_bytes)
        station.server.requests = 0
        sent = 0
        joins = []

        def write(chunk):
            nonlocal sent
            if sent % len(station.audio) == 0:
                self.assertTrue(chunk.startswith(b"ID3"))
                if len(joins) == 2:
                    raise ConnectionResetError
                joins.append(sent)
            sent += len(chunk)
            self.assertLessEqual(sent, 2 * len(station.audio))

        station.wfile.write.side_effect = write
        with patch.object(bench.time, "monotonic", return_value=0), patch.object(bench.time, "sleep") as sleep:
            bench.Station.do_GET(station)
        self.assertEqual(joins, [0, len(station.audio)])
        self.assertAlmostEqual(sleep.call_args.args[0], 2 * 2049408 / 32000)

    def test_live_only_has_one_connection_and_no_public_clock(self):
        good = dict(status="Playing", seekable=False, position=0, requests=1, active=1, ring=[])
        endurance.check_live_only(**good)
        for changed in (dict(status="Paused"), dict(seekable=True), dict(position=1),
                        dict(requests=2), dict(active=0), dict(ring=["history"])):
            with self.subTest(changed=changed), self.assertRaises(RuntimeError):
                endurance.check_live_only(**(good | changed))

    def test_capture_window(self):
        for second in range(60):
            now = dt.datetime(2026, 12, 31, 23, 59, second, 500000, tzinfo=dt.timezone.utc)
            rule = endurance.schedule(now, 30, "loopback")
            start = dt.datetime.fromisoformat(rule["date"] + "T" + rule["startTime"] + "+00:00")
            self.assertEqual(rule["timezone"], "UTC")
            self.assertEqual(rule["endTime"], (start + dt.timedelta(minutes=30)).strftime("%H:%M"))
            self.assertEqual((start - now).total_seconds() - rule["preRollSeconds"], 12.5)

    def test_rolling_position(self):
        check = endurance.check_transport
        check("delayed", "Playing", 2, 50, 40, 10)
        check("delayed", "Playing", 2, 1850, 1790, 10)
        check("live", "Playing", 2, 1900, 1800, 0)
        check("delayed", "Playing", 2, 350, 290, 10, window=300)
        with self.assertRaises(RuntimeError):
            check("delayed", "Playing", 2, 350, 340, 10, window=300)
        for args in (("Stopped", 2, 50, 40), ("Playing", 3, 50, 40),
                     ("Playing", 2, 50, 15), ("Playing", 2, 1850, 1800),
                     ("Playing", 2, 1850, 1765)):
            with self.subTest(args=args), self.assertRaises(RuntimeError):
                check("delayed", *args, 10)

    def test_resource_bounds(self):
        baseline = dict(open_fds=31, rss_mib=150)
        limit = endurance.RING_BYTES
        endurance.check_resources(baseline, baseline, limit, 1920)
        for row, size in ((dict(baseline, open_fds=40), limit), (dict(baseline, rss_mib=215), limit),
                          (baseline, 0), (baseline, limit - 1), (baseline, limit + 1)):
            with self.subTest(row=row, size=size), self.assertRaises(RuntimeError):
                endurance.check_resources(row, baseline, size, 1920)

    def test_capture_validation(self):
        row = dict(status="complete", filename="saved.opus", bytes=80000, durationSeconds=59.5,
                   captureStart="2026-12-31T23:59:30Z", captureEnd="2027-01-01T00:00:30Z")
        endurance.check_capture(row, 80000)
        for change in (dict(status="partial"), dict(filename="saved.partial"), dict(bytes=80001),
                       dict(durationSeconds=30)):
            with self.subTest(change=change), self.assertRaises(RuntimeError):
                endurance.check_capture(dict(row, **change), 80000)

    def test_release_of_playback_and_capture_resources(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(endurance, "rewind_files") as ring:
            folder = Path(tmp)
            (folder / "Audio").mkdir()
            ring.return_value = []
            endurance.check_release(1, folder, 0)
            with self.assertRaises(RuntimeError):
                endurance.check_release(1, folder, 1)
            ring.return_value = ["open"]
            with self.assertRaises(RuntimeError):
                endurance.check_release(1, folder, 0)
            ring.return_value = []
            (folder / "Audio" / "pending.partial").touch()
            with self.assertRaises(RuntimeError):
                endurance.check_release(1, folder, 0)


class StartupTests(unittest.TestCase):
    def exercise(self, requests=1, status="Playing", initial=0):
        self.requests = 4
        self.status = status
        self.position = initial
        self.new_requests = requests
        with patch.object(bench.time, "monotonic", side_effect=[1.5, 1.875]), \
                patch.object(bench, "wait", lambda check: self.assertTrue(check())):
            return bench.first_progress(self, self, self, start=1, ready=1.4)

    def Get(self, interface, key, timeout):
        return {"PlaybackStatus": self.status, "Position": self.position}[key]

    def Play(self, timeout):
        self.request_at = 1.503
        self.requests += self.new_requests
        self.position = 10000

    def test_relative_timings(self):
        self.assertEqual(self.exercise(), dict(ready_ack_ms=400, play_to_request_ms=3,
                                               play_to_progress_ms=375, launch_to_progress_ms=875))

    def test_rejects_invalid_sessions(self):
        for case in (dict(requests=2), dict(status="Paused"), dict(initial=100)):
            with self.subTest(case=case), self.assertRaises(RuntimeError):
                self.exercise(**case)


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

    def exercise(self, fault=None, settle=0):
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
            bench.soak(123, self, self, self.workspace, lambda: self.visible, self, 2, 5, settle)

    def test_one_stream_per_cycle(self):
        self.exercise()
        self.assertEqual(self.windows, [
            (phase, phase != "background", cycle)
            for cycle in (1, 2) for phase in ("background", "paused", "resumed", "stopped")
        ])

    def test_final_idle_sample(self):
        self.exercise(settle=60)
        self.assertEqual(len(self.windows), 9)
        self.assertEqual(self.windows[-1], ("settled", True, 2))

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
