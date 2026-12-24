"""Run the silent two-station Qt workflow with extended animated scene changes on Linux."""
import argparse
import os
from pathlib import Path
import re
import subprocess
import tempfile
from typing import NamedTuple


class Sample(NamedTuple):
    rss: int
    descriptors: int
    cpu: float


def sample(pid):
    proc = Path("/proc") / str(pid)
    # The command name in parentheses may contain whitespace. Fields 14
    # and 15 include CPU for threads that exited between passes.
    fields = (proc / "stat").read_text().rsplit(")", 1)[1].split()
    cpu = (int(fields[11]) + int(fields[12])) / os.sysconf("SC_CLK_TCK")
    for line in (proc / "status").read_text().splitlines():
        if line.startswith("VmRSS:"):
            return Sample(int(line.split()[1]), len(list((proc / "fd").iterdir())), cpu)
    raise RuntimeError(f"No resident memory reading for {pid}")


def helper_pid(pid, binary):
    # Only inspect children of this test. A running installation is unrelated.
    for child in Path(f"/proc/{pid}/task/{pid}/children").read_text().split():
        proc = Path("/proc") / child
        if (proc / "exe").resolve() == binary:
            return int(child)
    raise RuntimeError("No resident audio helper during recording")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("build", type=Path)
    parser.add_argument("--cycles", type=int, default=32)
    args = parser.parse_args()
    if not 3 <= args.cycles <= 240:
        parser.error("Choose 3–240 cycles of the city scenes")
    build = args.build.resolve()
    helper = (build / "a-sports-audio").resolve(strict=True)
    samples = []
    audio_pid = None
    with tempfile.TemporaryDirectory() as scratch:
        # Qt Test normally stops a single function at five minutes. Keep a
        # finite watchdog proportional to the requested number of animations.
        env = dict(os.environ, HOME=scratch, XDG_CONFIG_HOME=scratch, XDG_DATA_HOME=scratch,
                   XDG_CACHE_HOME=scratch, XDG_STATE_HOME=scratch, QT_QPA_PLATFORM="offscreen",
                   QT_QUICK_BACKEND="software", SPORTS_TEST_HELPER=str(helper),
                   SPORTS_GAME_CAPTURES="", SPORTS_DVR_SCENE_CYCLES=str(args.cycles),
                   QTEST_FUNCTION_TIMEOUT=str(1000 * (90 + 24 * args.cycles)))
        with subprocess.Popen([build / "live_audio_tests", "liveSession:dvr"], env=env,
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True) as test:
            try:
                for line in test.stdout:
                    print(line.rstrip(), flush=True)
                    match = re.search(r"DVR scene pass (\d+) elapsed_ms (\d+)", line)
                    if match:
                        if int(match[1]) != len(samples) + 1:
                            raise RuntimeError("Missing or repeated scene pass")
                        current = helper_pid(test.pid, helper)
                        if audio_pid is not None and audio_pid != current:
                            raise RuntimeError("Audio helper restarted during scene changes")
                        audio_pid = current
                        qt, audio = sample(test.pid), sample(audio_pid)
                        samples.append((int(match[2]), qt, audio))
                        print(f"Helper RSS {audio.rss} KiB, open FDs Qt {qt.descriptors} "
                              f"helper {audio.descriptors}", flush=True)
                if test.wait():
                    raise SystemExit("DVR workflow failed")
            finally:
                if test.poll() is None:
                    test.terminate()
    if len(samples) != args.cycles:
        raise SystemExit(f"Expected {args.cycles} samples, received {len(samples)}")
    # Compare like-for-like, after the first round populated the caches.
    elapsed, qt_samples, audio_samples = zip(*samples[1:])
    seconds = (elapsed[-1] - elapsed[0]) / 1000
    for label, values in (("Qt", qt_samples), ("Helper", audio_samples)):
        rss, fds, cpu = zip(*values)
        print(f"{label} after warm-up, MiB min {min(rss)/1024:.1f}, "
              f"max {max(rss)/1024:.1f}, last {rss[-1]/1024:.1f}, "
              f"FDs {min(fds)}–{max(fds)} (change {fds[-1]-fds[0]:+d}), "
              f"CPU {(cpu[-1]-cpu[0])*100/seconds:.1f}% of one core")


if __name__ == "__main__":
    main()
