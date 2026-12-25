"""Measure click-to-frame feedback in a completed Linux Qt 6 build.

cmake -S . -B build/latency -G Ninja -DCMAKE_BUILD_TYPE=Release -DSPORTS_BUILD_AUDIO=OFF
cmake --build build/latency --target sports_tests
python3 tests/benchmark_interactions.py build/latency

Run on an otherwise idle host. Results describe the embedded demo QML in that
build. The offscreen software swap excludes compositor, screen, audio and network
latency. The seek interval is between consecutive feedback frames at saturation,
including input dispatch and state checks. It is not a display refresh interval.
"""

import argparse
from pathlib import Path
import shlex
import subprocess
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("build", type=Path)
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]

    # Reuse the target's QML, packed artwork and optional platform libraries.
    # Ask Ninja for link inputs only. Never execute its commands or rebuild the app.
    commands = subprocess.check_output(["ninja", "-t", "commands", "sports_tests"], cwd=args.build, text=True)
    link = shlex.split(commands.splitlines()[-1])
    start = link.index("sports_tests") + 1
    inputs = link[start:link.index("&&", start)] if "&&" in link[start:] else link[start:]
    if "libsports_core.a" not in inputs:
        parser.error("Expected the Linux Ninja sports_tests link inputs")
    flags = subprocess.check_output(["pkg-config", "--cflags", "Qt6QuickTest", "Qt6QuickControls2",
                                     "Qt6Svg", "Qt6Test"], text=True)
    with tempfile.TemporaryDirectory() as temp:
        driver = Path(temp) / "benchmark"
        subprocess.run(["c++", "-fPIC", "-O2", "-std=c++20", "-I", root / "src", "-I", root / "scores",
                        *shlex.split(flags), Path(__file__).with_suffix(".cpp").resolve(), *inputs, "-o", driver],
                       cwd=args.build, check=True)
        env = dict(PATH="/usr/bin:/bin", HOME=temp, XDG_RUNTIME_DIR=temp, LANG="C.UTF-8",
                   QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software", QSG_RENDER_LOOP="basic")
        subprocess.run([driver], cwd=temp, env=env, check=True, timeout=60)


if __name__ == "__main__":
    main()
