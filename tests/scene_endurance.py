"""Run the silent two-station Qt workflow with extended animated scene changes on Linux."""
import argparse
import os
from pathlib import Path
import re
import subprocess
import tempfile


def sample_helper(pid, binary):
    # Only inspect children of this test. A running installation is unrelated.
    for child in Path(f"/proc/{pid}/task/{pid}/children").read_text().split():
        proc = Path("/proc") / child
        if (proc / "exe").resolve() == binary:
            for line in (proc / "status").read_text().splitlines():
                if line.startswith("VmRSS:"):
                    return int(line.split()[1])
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
                    match = re.search(r"DVR scene pass (\d+).*VmRSS: (\d+) kB", line)
                    if match:
                        samples.append((int(match[2]), sample_helper(test.pid, helper)))
                        print(f"Helper RSS {samples[-1][1]} KiB", flush=True)
                if test.wait():
                    raise SystemExit("DVR workflow failed")
            finally:
                if test.poll() is None:
                    test.terminate()
    if len(samples) != args.cycles:
        raise SystemExit(f"Expected {args.cycles} samples, received {len(samples)}")
    for label, values in zip(("Qt", "Helper"), zip(*samples)):
        warm = values[1:]
        print(f"{label} after warm-up, MiB min {min(warm)/1024:.1f}, "
              f"max {max(warm)/1024:.1f}, last {warm[-1]/1024:.1f}")


if __name__ == "__main__":
    main()
