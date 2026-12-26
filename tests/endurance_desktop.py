#!/usr/bin/env python3
"""Linux desktop run with a rolling capture or a Live only listening session.

Run with a built GUI beside its matching helper. Needs the dependencies of
tools/benchmark_desktop.py and ffmpeg (recording) or wtype (Live only).
Emits JSON lines. Uses only loopback.
"""
from contextlib import ExitStack
import argparse
import datetime as dt
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import threading
import time
from unittest.mock import patch

from recorder_helper import LoopbackServer, helper

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import benchmark_desktop as bench

# audio/history.go and audio/disk.go: 352 pages plus one for decoder preroll.
RING_BYTES = 353 * 256 * 320
REWIND_SECONDS = 1800


class Station(bench.Station):
    def do_GET(self):
        with self.server.lock:
            self.server.active += 1
        try:
            super().do_GET()
        finally:
            with self.server.lock:
                self.server.active -= 1


def schedule(now, minutes, url):
    # The schedule uses whole minutes. Pre-roll starts capture 12–13 seconds
    # from now regardless of the current second, local zone or DST transition.
    start = (now + dt.timedelta(seconds=80)).replace(second=0, microsecond=0)
    end = start + dt.timedelta(minutes=minutes)
    return dict(kind="once", date=start.strftime("%Y-%m-%d"), timezone="UTC", enabled=True,
                startTime=start.strftime("%H:%M"), endTime=end.strftime("%H:%M"),
                stationId="custom-endurance", stationName="Loopback", streamUrl=url,
                preRollSeconds=int((start - now).total_seconds()) - 12,
                postRollSeconds=0, label="Endurance")


def check_transport(phase, status, requests, elapsed, position, delay, window=REWIND_SECONDS):
    if status != "Playing" or requests != 2:
        raise RuntimeError(f"{phase}: changed transport or unexpected connection")
    # Once the ring fills, MPRIS Position is relative to the moving oldest
    # sample. A healthy delayed player holds the same offset while hidden.
    expected = min(elapsed, window) - delay
    if abs(position - expected) > 2:
        raise RuntimeError(f"{phase}: expected {expected:.2f}s, observed {position:.2f}s")


def check_growth(row, baseline):
    # Generous same-session growth guards, independent of host library sizes.
    if row["open_fds"] > baseline["open_fds"] + 8 or row["rss_mib"] > baseline["rss_mib"] + 64:
        raise RuntimeError("Excessive descriptor or RSS growth")


def check_resources(row, baseline, ring, elapsed):
    check_growth(row, baseline)
    if not 0 < ring <= RING_BYTES or (elapsed > REWIND_SECONDS + 15 and ring != RING_BYTES):
        raise RuntimeError(f"Unexpected rewind size: {ring}")


def rewind_files(pid):
    # Linux unlinks the private ring before the first write.
    return [fd for proc in bench.tree(pid) for fd in (proc / "fd").iterdir()
            if fd.resolve().name.startswith("a-sports-rewind-")]


def rewind_size(pid):
    sizes = [fd.stat().st_size for fd in rewind_files(pid)]
    if len(sizes) != 1:
        raise RuntimeError(f"Expected one private disk ring, found {len(sizes)}")
    return sizes[0]


def check_capture(row, size):
    planned = (dt.datetime.fromisoformat(row["captureEnd"].replace("Z", "+00:00")) -
               dt.datetime.fromisoformat(row["captureStart"].replace("Z", "+00:00"))).total_seconds()
    # Playable is computed by the helper on read. Verify the actual file
    # with FFmpeg below, independent of the persisted snapshot.
    if (row["status"] != "complete" or not row["filename"].endswith(".opus") or size <= 0
            or size != row["bytes"] or abs(row["durationSeconds"] - planned) > 3):
        raise RuntimeError("Incomplete or truncated scheduled capture")


def check_release(pid, library, active):
    if rewind_files(pid) or any((library / "Audio").glob("*.partial")) or active:
        raise RuntimeError("Rewind file, partial capture or station connection remained after Stop")


def check_live_only(status, seekable, position, requests, active, ring):
    if status != "Playing" or seekable or position:
        raise RuntimeError("Expected playback without a rewind timeline")
    if requests != 1 or active != 1 or ring:
        raise RuntimeError("Live only opened another stream or disk history")


def listen_live_only(pid, msg, env, player, get, server, visible, minutes):
    # Use only the private Wayland socket created by bench.desktop.
    def window():
        return next((w for w in bench.windows(msg("-t", "get_tree"))
                     if w["pid"] == pid and w["focused"]), None)

    def key(*args):
        bench.wait(window)
        subprocess.run(["wtype", "-s", "100", *args, "-s", "100"], env=env, check=True, timeout=4)

    def switch(compact):
        key("-M", "ctrl", "-k", "e", "-m", "ctrl")
        bench.wait(lambda: (w := window()) and (w["window_rect"]["width"] <= 600) == compact)

    def steady():
        check_live_only(get("PlaybackStatus"), get("CanSeek"), get("Position"),
                        server.requests, server.active, rewind_files(pid))

    bench.wait(lambda: get("PlaybackStatus") == "Playing")
    steady()
    baseline = {}
    for cycle in range(1, minutes + 1):
        switch(True)
        for phase, seconds in (("compact", 10), ("background", 35), ("visible", 15)):
            if phase == "background":
                msg("workspace 2")
                bench.wait(lambda: not visible())
            elif phase == "visible":
                msg("workspace 1")
                bench.wait(visible)
                switch(False)
            steady()
            row = bench.measure(pid, "sports", phase, seconds, cycle=cycle)
            steady()
            check_growth(row, baseline.setdefault(phase, row))

    # Live only has no MPRIS position until Pause. Use the retained audio
    # to verify resume, then the same Go live shortcut used by listeners.
    player.Pause(timeout=3)
    bench.wait(lambda: get("PlaybackStatus") == "Paused" and get("CanSeek"))
    held = int(get("Position"))
    time.sleep(4)
    if int(get("Position")) != held or rewind_files(pid):
        raise RuntimeError("Temporary pause moved or wrote a rewind file")
    player.Play(timeout=3)
    bench.wait(lambda: get("PlaybackStatus") == "Playing" and int(get("Position")) > held + 1_000_000)
    before = int(get("Position"))
    started = time.monotonic()
    player.Seek(30_000_000, timeout=3)
    # Subtract normal clock progress. A no-op Seek must fail even if
    # playback eventually crosses the original four-second pause.
    bench.wait(lambda: int(get("Position")) - before > (time.monotonic() - started + 2) * 1e6)
    key("-k", "g")
    bench.wait(lambda: not get("CanSeek"))
    steady()
    bench.emit(check="live_only", cycles=minutes, requests=server.requests, rewind_files=0)


def listen(app, msg, bus, server, library, minutes, rewind_minutes, env):
    import dbus

    def visible():
        return any(w["pid"] == app.pid and w["visible"]
                   for w in bench.windows(msg("-t", "get_tree")))

    service = bench.MPRIS + ".ASportsApp"
    bench.wait(lambda: bus.name_has_owner(service) and visible())
    obj = bus.get_object(service, "/org/mpris/MediaPlayer2")
    player = dbus.Interface(obj, bench.MPRIS + ".Player")
    props = dbus.Interface(obj, dbus.PROPERTIES_IFACE)

    def get(key):
        return props.Get(bench.MPRIS + ".Player", key, timeout=3)

    def capture():
        rows = json.loads((library / "recordings.json").read_text())["recordings"]
        if len(rows) != 1:
            raise RuntimeError(f"Expected one recording, found {len(rows)}")
        row = rows[0]
        path = library / "Audio" / Path(row["filename"]).name
        try:
            return row, path, path.stat().st_size
        except FileNotFoundError:
            # Finalization renames the file before replacing the index.
            return None

    def checkpoint(phase, delay):
        elapsed = time.monotonic() - began
        position = int(get("Position")) / 1e6
        check_transport(phase, get("PlaybackStatus"), server.requests, elapsed, position, delay,
                        rewind_minutes * 60)
        bench.emit(check=phase, elapsed=round(elapsed, 3), position=position, requests=server.requests)

    bench.wait(lambda: any((p / "exe").resolve().name == "a-sports-audio" for p in bench.tree(app.pid)))
    idle = bench.measure(app.pid, "sports", "idle", 3)
    if server.requests or get("PlaybackStatus") != "Stopped":
        raise RuntimeError("Expected idle desktop before playback and scheduled capture")
    player.Play(timeout=3)
    if not rewind_minutes:
        listen_live_only(app.pid, msg, env, player, get, server, visible, minutes)
        stop_and_check(app, player, get, server, library, idle, 1)
        return
    bench.wait(lambda: get("Position") > 0)
    began = time.monotonic()
    bench.measure(app.pid, "sports", "warmup", 15)
    baseline = {}
    previous_size = 0
    cycle = 0
    while True:
        cycle += 1
        checkpoint("live", 0)
        player.Seek(-10_000_000, timeout=3)
        time.sleep(1)
        checkpoint("rewound", 10)
        for phase, seconds in (("background", 25), ("visible", 30)):
            background = phase == "background"
            msg("workspace 2" if background else "workspace 1")
            bench.wait(lambda: visible() != background)
            if not background:
                player.Seek(2_000_000_000, timeout=3)
                time.sleep(1)
                checkpoint("caught_up", 0)
            row = bench.measure(app.pid, "sports", phase, seconds if minutes >= 5 else 5, cycle=cycle)
            checkpoint("delayed" if background else "playing", 10 if background else 0)
            elapsed = time.monotonic() - began
            ring = rewind_size(app.pid)
            check_resources(row, baseline.setdefault(phase, row), ring, elapsed)
            recording, path, size = bench.wait(capture)
            state = recording["status"]
            if state == "recording" and size <= previous_size:
                raise RuntimeError("Capture stopped growing")
            if state not in ("recording", "complete") or (cycle == 1 and state != "recording"):
                raise RuntimeError(f"Unexpected recording state: {state}")
            previous_size = size
            bench.emit(cycle=cycle, phase=phase, rewind_bytes=ring, capture_bytes=size, recording=state)
        if elapsed > minutes * 60 + 180:
            raise RuntimeError("Capture deadline exceeded")
        if state == "complete" and (minutes < 30 or elapsed >= 1920):
            break

    check_capture(recording, size)
    subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-xerror", "-protocol_whitelist", "file",
                    "-i", path, "-f", "null", "-"], check=True, timeout=60)
    bench.emit(check="decoded", seconds=recording["durationSeconds"], capture_bytes=size)
    stop_and_check(app, player, get, server, library, idle, 2)
    bench.emit(check="complete", cycles=cycle, seconds=recording["durationSeconds"], requests=server.requests)


def stop_and_check(app, player, get, server, library, idle, expected):
    player.Stop(timeout=3)
    bench.wait(lambda: get("PlaybackStatus") == "Stopped")
    bench.wait(lambda: server.active == 0)
    time.sleep(2)
    stopped = bench.measure(app.pid, "sports", "stopped", 5)
    if get("PlaybackStatus") != "Stopped" or server.requests != expected:
        raise RuntimeError("Unexpected transport or connection after Stop")
    check_release(app.pid, library, server.active)
    check_growth(stopped, idle)
    bench.emit(check="released", active=server.active, fd_delta=stopped["open_fds"] - idle["open_fds"],
               rss_delta_mib=round(stopped["rss_mib"] - idle["rss_mib"], 2))


def exercise(exe, minutes, rewind_minutes):
    with tempfile.TemporaryDirectory() as tmp, ExitStack() as stack:
        root = Path(tmp)
        env, msg, bus = bench.desktop(root, stack)
        server = stack.enter_context(LoopbackServer(Station))
        server.requests = 0
        server.active = 0
        server.lock = threading.Lock()
        threading.Thread(target=server.serve_forever, daemon=True).start()
        stack.callback(server.shutdown)
        url = f"http://127.0.0.1:{server.server_port}/fixture.mp3"
        profile = root / "config/a-sports-app/live/profile.json"
        profile.parent.mkdir(parents=True)
        settings = dict(enabledLeagues=[], alerts=False, rewindMinutes=rewind_minutes)
        profile.write_text(json.dumps(dict(version=1, settings=settings)))
        env.update(A_SPORTS_APP_WEEI_URL=url, A_SPORTS_APP_WBZ_URL=url)
        library = root / "data/a-sports-app/dvr"
        library.mkdir(parents=True)
        if rewind_minutes:
            # Seed the schedule, then release the library lock before starting Qt.
            with patch.dict(os.environ, env, clear=True), helper(exe.with_name("a-sports-audio"),
                                                               library, strict=True) as recorder:
                recorder.dvr("schedule", schedule=schedule(dt.datetime.now(dt.timezone.utc), minutes, url))
            if server.requests:
                raise RuntimeError("Capture started before desktop launch")
        elif not msg('for_window [title="^A Sports App$"] floating enable')[0]["success"]:
            raise RuntimeError("Cannot isolate player geometry")
        app = stack.enter_context(bench.process([exe, "--mode", "live", "--null-output",
                                                 "--view", "radio"], env))
        listen(app, msg, bus, server, library, minutes, rewind_minutes, env)


def terminate(signum, frame):
    # Unwind ExitStack even when an external runner terminates the driver.
    raise SystemExit(128 + signum)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("exe", type=Path, help="built a-sports-app executable")
    parser.add_argument("--minutes", type=int, default=30,
                        help="scheduled minutes or Live only cycles (default 30)")
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--live-only", action="store_true",
                       help="1–720 one-minute desktop cycles, without a recording (requires wtype)")
    modes.add_argument("--rewind-minutes", type=int, choices=(5, 15, 30), default=30,
                        help="live rewind window (default 30 minutes)")
    args = parser.parse_args()
    limit = 720 if args.live_only else 30
    if not 1 <= args.minutes <= limit:
        parser.error(f"Select 1–{limit} minutes")
    signal.signal(signal.SIGTERM, terminate)
    exercise(args.exe.resolve(strict=True), args.minutes, 0 if args.live_only else args.rewind_minutes)
