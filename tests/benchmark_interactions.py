"""Measure click-to-frame feedback in a completed Linux Qt 6 build.

cmake -S . -B build/latency -G Ninja -DCMAKE_BUILD_TYPE=Release -DSPORTS_BUILD_AUDIO=OFF
cmake --build build/latency --target sports_tests
python3 tests/benchmark_interactions.py build/latency

Run on an otherwise idle host. The default uses the embedded demo. The live UI
probe requires headers matching the build and uses a fresh temporary profile.
The offscreen software swap excludes compositor, screen, audio and network
latency. The seek interval is between consecutive feedback frames at saturation,
including input dispatch and state checks. It is not a display refresh interval.
"""

import argparse
from contextlib import ExitStack
from http.server import ThreadingHTTPServer
import os
import sys
from pathlib import Path
import shlex
import shutil
import subprocess
import tempfile
import threading


def playback_fixture(stack, env, build):
    sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
    from benchmark_desktop import Station
    helper = (build / "a-sports-audio").resolve(strict=True)
    server = stack.enter_context(ThreadingHTTPServer(("127.0.0.1", 0), Station))
    server.requests = 0
    threading.Thread(target=server.serve_forever, daemon=True).start()
    stack.callback(server.shutdown)
    env.update(SPORTS_TEST_HELPER=str(helper),
               A_SPORTS_APP_WEEI_URL=f"http://127.0.0.1:{server.server_port}/fixture.mp3")
    return server


def check_cpu_pair(gui, worker):
    if not sys.platform.startswith("linux"):
        raise ValueError("--cpu-pair requires Linux affinity and topology information")
    allowed = os.sched_getaffinity(0)
    if gui == worker or not {gui, worker} <= allowed:
        raise ValueError("Choose two different CPUs available to this process")

    def siblings(cpu):
        path = Path(f"/sys/devices/system/cpu/cpu{cpu}/topology/thread_siblings_list")
        return path.read_text().strip()

    if siblings(gui) != siblings(worker):
        raise ValueError("Both CPUs must be hardware threads of the same core")
    if not shutil.which("taskset"):
        raise ValueError("The CPU contention probe needs taskset")


def start_worker(stack, cpu, timeout):
    # Cap the worker lifetime independently in case the driver exits abnormally.
    work = f"""import time
end = time.monotonic() + {timeout}
while time.monotonic() < end:
    pass
"""
    worker = stack.enter_context(subprocess.Popen(["taskset", "-c", str(cpu), sys.executable, "-c", work]))
    stack.callback(worker.terminate)
    return worker


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("build", type=Path)
    parser.add_argument("--profile", action="store_true",
                        help="trace each player click, resize and render stage through the matching swap")
    parser.add_argument("--cpu-pair", nargs=2, type=int, metavar=("GUI", "WORKER"),
                        help="pin the driver and one busy worker to sibling CPUs for a short playback comparison")
    parser.add_argument("--share-gui-cpu", action="store_true",
                        help="with --cpu-pair, also compete for time on the GUI's own logical CPU")
    parser.add_argument("--memory-stress", action="store_true",
                        help="check page release and sample RSS and objects over 250 short round trips "
                             "(demo by default, add --live-switches for live UI)")
    parser.add_argument("--score-seconds", type=int, default=0,
                        help="spread playback switches across 20–43200 seconds of local NHL refreshes")
    parser.add_argument("--score-trips", type=int,
                        help="timed round trips per compact size for --score-seconds (1–24, default 24)")
    leagues = parser.add_mutually_exclusive_group()
    leagues.add_argument("--all-leagues", action="store_true",
                         help="replay all eight supported leagues each second with --score-seconds")
    leagues.add_argument("--multi-league", action="store_true",
                        help="also replay NBA, NFL and Premier League each second with --score-seconds")
    expiry = parser.add_mutually_exclusive_group()
    expiry.add_argument("--playback", choices=("live-only", "rewind"),
                        help="switch while decoding a paced loopback MP3 through the matching silent helper")
    expiry.add_argument("--live-switches", action="store_true",
                        help="repeat tall and short switches using isolated live Radio without polling or audio")
    expiry.add_argument("--live-restore", action="store_true",
                        help="time a 32-second live Radio visit without score polling or an audio helper")
    expiry.add_argument("--first-restore", action="store_true",
                        help="measure only the first 32-second compact visit without prior toggles or seeks")
    expiry.add_argument("--settled", action="store_true",
                        help="also verify release and time one restore after 32 seconds in compact Radio")
    surfaces = parser.add_mutually_exclusive_group()
    surfaces.add_argument("--headless-wayland", action="store_true",
                          help="Use a private Sway compositor with software rendering")
    surfaces.add_argument("--wayland", action="store_true",
                          help="Show the demo on the current Wayland display (use a floating window)")
    args = parser.parse_args()
    if args.score_trips is not None and (not args.score_seconds or not 1 <= args.score_trips <= 24):
        parser.error("--score-trips requires --score-seconds and a count from 1 to 24")
    if (args.multi_league or args.all_leagues) and not args.score_seconds:
        parser.error("League replay requires --score-seconds")
    if args.score_seconds and (not args.playback or not 20 <= args.score_seconds <= 43200):
        parser.error("--score-seconds requires --playback and a duration from 20 to 43200 seconds")
    if args.memory_stress and (args.playback or args.live_restore or args.first_restore or args.settled):
        parser.error("--memory-stress cannot be combined with playback or expiry checks")
    if args.share_gui_cpu and not args.cpu_pair:
        parser.error("--share-gui-cpu requires --cpu-pair")
    if args.cpu_pair:
        if not args.playback or args.score_seconds > 60:
            parser.error("--cpu-pair requires --playback with at most 60 seconds of score replay")
        try:
            check_cpu_pair(*args.cpu_pair)
        except (ValueError, OSError) as error:
            parser.error(str(error))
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
    with tempfile.TemporaryDirectory() as temp, ExitStack() as stack:
        driver = Path(temp) / "benchmark"
        subprocess.run(["c++", "-fPIC", "-O2", "-std=c++20", "-I", root / "src", "-I", root / "scores",
                        *shlex.split(flags), Path(__file__).with_suffix(".cpp").resolve(), *inputs, "-o", driver],
                       cwd=args.build, check=True)
        env = dict(PATH="/usr/bin:/bin", HOME=temp, XDG_RUNTIME_DIR=temp, LANG="C.UTF-8",
                   QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software")
        if args.headless_wayland:
            sys.path.insert(0, str(root / "tools"))
            from benchmark_desktop import desktop
            env, msg, _ = desktop(Path(temp), stack)
            # Only the private compositor receives this rule. Resizing is part of the test.
            result = msg('for_window [title="^A Sports App"] floating enable')
            if not result[0].get("success"):
                raise RuntimeError("Could not float the private benchmark window")
        elif args.wayland:
            name = os.getenv("WAYLAND_DISPLAY")
            runtime = os.getenv("XDG_RUNTIME_DIR")
            if not name or not runtime:
                parser.error("Run --wayland inside an active Wayland session")
            env.update(QT_QPA_PLATFORM="wayland", WAYLAND_DISPLAY=str(Path(runtime) / name),
                       DBUS_SESSION_BUS_ADDRESS="disabled:")
            # Let Qt choose the display's normal graphics backend.
            env.pop("QT_QUICK_BACKEND")
        env["QSG_RENDER_LOOP"] = "basic"
        command = [driver]
        if args.memory_stress:
            command.append("--memory-stress")
        if args.profile:
            command.append("--profile")
        server = None
        if args.playback:
            server = playback_fixture(stack, env, args.build)
            command.append("--playback")
            if args.score_seconds:
                env["SPORTS_TEST_SCORE_FIXTURE"] = str(root / "scores/tests/fixtures/nhl/live.json")
                command.extend(["--score-seconds", str(args.score_seconds)])
                if args.score_trips:
                    command.extend(["--score-trips", str(args.score_trips)])
                if args.all_leagues:
                    command.append("--all-leagues")
                if args.multi_league:
                    command.append("--multi-league")
            if args.playback == "rewind":
                command.append("--rewind")
        elif args.live_switches:
            command.append("--live-switches")
        elif args.live_restore:
            command.append("--live-restore")
        elif args.first_restore:
            command.append("--first-restore")
        elif args.settled:
            command.append("--settled")
        timeout = 150 if args.memory_stress else (100 if args.settled else 60)
        timeout += args.score_seconds
        workers = []
        if args.cpu_pair:
            gui, sibling = args.cpu_pair
            print(f"cpu_pair gui={gui} worker={sibling}", flush=True)
            workers.append(start_worker(stack, sibling, timeout))
            if args.share_gui_cpu:
                print(f"extra_worker cpu={gui}", flush=True)
                workers.append(start_worker(stack, gui, timeout))
            command = ["taskset", "-c", str(gui), *command]
        subprocess.run(command, cwd=temp, env=env, check=True, timeout=timeout)
        if any(worker.poll() is not None for worker in workers):
            raise RuntimeError("Contention worker exited before the benchmark finished")
        if server and server.requests != 1:
            raise RuntimeError(f"Expected one stream request, got {server.requests}")
        if server:
            print(f"playback_passed mode={args.playback} requests={server.requests}")


if __name__ == "__main__":
    main()
