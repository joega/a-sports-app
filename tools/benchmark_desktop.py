#!/usr/bin/env python3
"""Linux desktop comparison on a private headless Sway and D-Bus session.

Needs sway, dbus-python, and a Wayland-capable build of each selected app.
Pass the extracted executable (not the AppImage). Each JSON line is one
launch or one sampling window. CPU is percent of one logical processor.
"""

import argparse
from contextlib import contextmanager, ExitStack
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import select
import signal
from statistics import median
import subprocess
import tempfile
import threading
import time

ROOT = Path(__file__).resolve().parents[1]
MPRIS = "org.mpris.MediaPlayer2"


def emit(**fields):
    print(json.dumps(fields), flush=True)


def wait(check):
    deadline = time.monotonic() + 12
    while time.monotonic() < deadline:
        value = check()
        if value:
            return value
        time.sleep(.005)
    raise TimeoutError(check)


@contextmanager
def process(args, env, **kwargs):
    child = subprocess.Popen(args, cwd=env["HOME"], env=env, start_new_session=True, **kwargs)
    try:
        yield child
    finally:
        if child.poll() is None:
            child.terminate()
            try:
                child.wait(timeout=4)
            except subprocess.TimeoutExpired:
                os.killpg(child.pid, signal.SIGKILL)
                child.wait()


def desktop(root, stack):
    import dbus

    env = dict(PATH="/usr/bin:/bin", LANG="C.UTF-8", HOME=str(root), XDG_RUNTIME_DIR=str(root),
               XDG_DATA_HOME=str(root / "data"), XDG_CONFIG_HOME=str(root / "config"),
               XDG_STATE_HOME=str(root / "state"), XDG_CACHE_HOME=str(root / "cache"),
               DBUS_SYSTEM_BUS_ADDRESS=f"unix:path={root}/no-system-bus",
               XDG_CURRENT_DESKTOP="sway", XDG_SESSION_TYPE="wayland", GSETTINGS_BACKEND="memory",
               WLR_BACKENDS="headless", WLR_RENDERER="pixman", LIBGL_ALWAYS_SOFTWARE="1",
               QT_QPA_PLATFORM="wayland", QT_QUICK_BACKEND="software",
               PULSE_SERVER=f"unix:{root}/no-pulse", ALSA_CONFIG_PATH="/dev/null")
    daemon = stack.enter_context(process([
        "dbus-daemon", "--nofork", "--print-address=1", f"--address=unix:path={root}/bus",
        f"--config-file={ROOT}/tests/desktop-bus.conf"], env, stdout=subprocess.PIPE, text=True))
    address = daemon.stdout.readline().strip()
    if not address.startswith(f"unix:path={root}/bus,"):
        raise RuntimeError("Private D-Bus unavailable")
    env["DBUS_SESSION_BUS_ADDRESS"] = address
    config = root / "sway.conf"
    config.write_text("output * mode 1366x920\nxwayland disable\n")
    sway = stack.enter_context(process(["sway", "-c", config], env))
    ipc = root / f"sway-ipc.{os.getuid()}.{sway.pid}.sock"
    env.update(SWAYSOCK=str(ipc), WAYLAND_DISPLAY=wait(
        lambda: ipc.is_socket() and next((f.name for f in root.glob("wayland-*") if f.is_socket()), None)))

    def msg(*args):
        if sway.poll() is not None:
            raise RuntimeError("Lost private Sway")
        return json.loads(subprocess.check_output(["swaymsg", "-s", ipc, "-r", *args],
                                                  cwd=root, env=env, timeout=4))

    outputs = msg("-t", "get_outputs")
    if len(outputs) != 1 or not outputs[0]["name"].startswith("HEADLESS-"):
        raise RuntimeError("Expected one headless output")
    return env, msg, dbus.bus.BusConnection(address)


class Station(BaseHTTPRequestHandler):
    # ballpark.mp3 is a constant 80 kbit/s. Pace both clients at the same rate.
    audio = (ROOT / "audio/ballpark.mp3").read_bytes()

    # Keep ID3 joins in the decoder workload. Counting the prefix as music
    # would slow the sender by 4.5 ms per loop, about 760 ms in three hours.
    tag_bytes = 10 + sum(byte << shift for byte, shift in zip(audio[6:10], (21, 14, 7, 0))) if audio.startswith(b"ID3") else 0

    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Type", "audio/mpeg")
        self.end_headers()
        self.server.request_at = time.monotonic()
        self.server.requests += 1
        deadline = time.monotonic()
        try:
            while True:
                for offset in range(0, len(self.audio), 1000):
                    chunk = self.audio[offset:offset + 1000]
                    self.wfile.write(chunk)
                    deadline += (len(chunk) - (self.tag_bytes if offset == 0 else 0)) / 10000
                    time.sleep(max(0, deadline - time.monotonic()))
        except ConnectionError:
            pass

    def log_message(self, *args):
        pass


def tree(pid):
    proc = Path("/proc") / str(pid)
    yield proc
    for task in proc.glob("task/*/children"):
        try:
            children = task.read_text().split()
        except FileNotFoundError:
            continue
        for child in children:
            yield from tree(child)


def sample(proc):
    # schedstat is per-thread. stat provides cumulative CPU including exited threads.
    stat = (proc / "stat").read_text().rsplit(")", 1)[1].split()
    memory = {line.split()[0]: int(line.split()[1]) for line in
              (proc / "smaps_rollup").read_text().splitlines() if line.startswith(("Rss:", "Pss:"))}
    return int(stat[11]) + int(stat[12]), memory["Rss:"] / 1024, memory["Pss:"] / 1024


def thread_switches(proc):
    # Read at the edges of the sample only. /proc/PID/status would omit
    # render, decoder and Go runtime threads.
    counts = {}
    for status in proc.glob("task/*/status"):
        try:
            lines = status.read_text(errors="replace").splitlines()
        except (FileNotFoundError, ProcessLookupError):
            continue
        fields = {line.split()[0]: int(line.split()[1]) for line in lines
                  if line.startswith(("voluntary_ctxt_switches:", "nonvoluntary_ctxt_switches:"))}
        if len(fields) == 2:
            counts[status.parent.name] = (fields["voluntary_ctxt_switches:"], fields["nonvoluntary_ctxt_switches:"])
    return counts


def switch_rates(before, after, seconds):
    # Short-lived threads have no pair of observations. Report that coverage
    # instead of interpreting lifetime counters as activity in this window.
    common = before.keys() & after.keys()
    delta = [(after[k][0] - before[k][0], after[k][1] - before[k][1]) for k in common]
    valid = [(a, b) for a, b in delta if a >= 0 and b >= 0]
    return dict(sampled_threads=len(valid), unmatched_threads=len(before.keys() | after.keys()) - len(valid),
                voluntary_per_sec=round(sum(a for a, _ in valid) / seconds, 2) if valid else None,
                involuntary_per_sec=round(sum(b for _, b in valid) / seconds, 2) if valid else None)


def measure(pid, name, phase, seconds, **context):
    procs = list(tree(pid))
    if name == "sports" and not any(p.joinpath("exe").resolve().name == "a-sports-audio" for p in procs):
        raise RuntimeError("Missing audio helper")
    switches = [thread_switches(p) for p in procs]
    start = time.monotonic()
    rows = []
    for i in range(seconds * 4 + 1):
        time.sleep(max(0, start + i / 4 - time.monotonic()))
        rows.append([sample(proc) for proc in procs])
    duration = time.monotonic() - start
    if set(tree(pid)) != set(procs):
        raise RuntimeError("Process tree changed during measurement")

    def metrics(samples):
        ticks, rss, pss = zip(*samples)
        return dict(cpu=round((ticks[-1] - ticks[0]) * 100 / os.sysconf("SC_CLK_TCK") / duration, 3),
                    rss_mib=round(median(rss), 2), pss_mib=round(median(pss), 2))

    result = dict(app=name, phase=phase, seconds=round(duration, 3), **context,
                  open_fds=sum(len(list((p / "fd").iterdir())) for p in procs),
                  **metrics([list(map(sum, zip(*row))) for row in rows]),
                  processes=[dict(exe=(p / "exe").resolve().name, **metrics(samples),
                                  **switch_rates(before, thread_switches(p), duration))
                             for p, samples, before in zip(procs, zip(*rows), switches)])
    emit(**result)
    return result


def windows(node):
    if node.get("shell"):
        yield node
    for child in node["nodes"] + node["floating_nodes"]:
        yield from windows(child)


def soak(pid, player, props, msg, mapped, server, cycles, seconds, settle_seconds=0):
    """Start on the second workspace with the original stream still playing."""
    def status():
        return props.Get(MPRIS + ".Player", "PlaybackStatus", timeout=3)

    def cursor():
        return int(props.Get(MPRIS + ".Player", "Position", timeout=3))

    for cycle in range(1, cycles + 1):
        if cycle > 1:
            player.Play(timeout=3)
            wait(lambda: server.requests >= cycle and status() == "Playing" and cursor() > 0)
            msg("workspace 2")
            wait(lambda: not mapped())

        def window(phase, expected):
            wait(lambda: status() == expected)
            time.sleep(1)  # Let queued timeline updates and resource cleanup settle.
            before = cursor()
            measure(pid, "sports", phase, seconds, cycle=cycle)
            advanced = cursor() - before
            if status() != expected or server.requests != cycle:
                raise RuntimeError(f"Unexpected transport or reconnect during {phase}, cycle {cycle}")
            if expected == "Playing":
                if advanced < seconds * 800000:
                    raise RuntimeError(f"Playback stalled during {phase}, cycle {cycle}")
            elif advanced != 0:
                raise RuntimeError(f"Cursor moved while {expected}, cycle {cycle}")
            emit(app="sports", cycle=cycle, check=phase, advanced_us=advanced, requests=server.requests)

        window("background", "Playing")
        msg("workspace 1")
        wait(mapped)
        player.Pause(timeout=3)
        window("paused", "Paused")
        player.Play(timeout=3)
        window("resumed", "Playing")
        player.Stop(timeout=3)
        window("stopped", "Stopped")
        if settle_seconds and cycle == cycles:
            # Compare equal windows, never average the wait into the samples.
            time.sleep(settle_seconds)
            if status() != "Stopped" or cursor() or server.requests != cycle:
                raise RuntimeError("Playback resumed while settling")
            window("settled", "Stopped")


def startup(app, bus, service, server, start):
    """Time the updater's readiness ACK and first published null-output progress.

    The ACK checks window visibility, audio hello and library availability on
    a 250 ms timer. Position is also sampled by the helper, so both are upper
    bounds. No physical device or speaker latency is measured.
    """
    import dbus

    if not select.select([app.stdout], [], [], 12)[0] or not os.read(app.stdout.fileno(), 128).startswith(b"ready "):
        raise RuntimeError("Missing desktop readiness acknowledgment")
    ready = time.monotonic()
    obj = bus.get_object(service, "/org/mpris/MediaPlayer2")
    player = dbus.Interface(obj, MPRIS + ".Player")
    props = dbus.Interface(obj, dbus.PROPERTIES_IFACE)
    return first_progress(player, props, server, start, ready)


def first_progress(player, props, server, start, ready):
    requests = server.requests
    interface = MPRIS + ".Player"
    if props.Get(interface, "Position", timeout=3) != 0:
        raise RuntimeError("Unexpected initial playback position")
    play = time.monotonic()
    player.Play(timeout=3)
    wait(lambda: server.requests > requests and props.Get(interface, "Position", timeout=3) > 0)
    progressed = time.monotonic()
    if server.requests != requests + 1 or server.request_at < play or props.Get(
            interface, "PlaybackStatus", timeout=3) != "Playing":
        raise RuntimeError("Unexpected station request or playback state")
    return dict(ready_ack_ms=round((ready - start) * 1000, 1),
                play_to_request_ms=round((server.request_at - play) * 1000, 1),
                play_to_progress_ms=round((progressed - play) * 1000, 1),
                launch_to_progress_ms=round((progressed - start) * 1000, 1))


def exercise(name, exe, runs, seconds, cycles=0, startup_only=False, settle_seconds=0):
    import dbus

    with tempfile.TemporaryDirectory() as tmp, ExitStack() as stack:
        root = Path(tmp)
        env, msg, bus = desktop(root, stack)
        server = stack.enter_context(ThreadingHTTPServer(("127.0.0.1", 0), Station))
        server.requests = 0
        threading.Thread(target=server.serve_forever, daemon=True).start()
        stack.callback(server.shutdown)
        url = f"http://127.0.0.1:{server.server_port}/fixture.mp3"
        profile = root / "config/a-sports-app/live/profile.json"
        profile.parent.mkdir(parents=True)
        profile.write_text(json.dumps(dict(version=1, settings=dict(enabledLeagues=[], alerts=False))))
        env.update(A_SPORTS_APP_WEEI_URL=url, A_SPORTS_APP_WBZ_URL=url)
        args = {"sports": ["--mode", "live", "--null-output", "--view", "radio"],
                "sportray": ["--profile", root / "fixture"],
                "yakker": ["-null", "-expanded", "-stream", url],
                "owner": ["-null", "-background", "-stream", url]}[name]
        service = MPRIS + (".ASportsApp" if name == "sports" else ".Yakker")
        command = [exe, *args]
        if startup_only:
            # Preserve the child PID for Sway and reserve fd 3 for the same
            # private readiness pipe used during an installed update.
            env["SPORTS_UPDATE_ACK"] = "3"
            command = ["/bin/sh", "-c", 'exec "$@" 3>&1 1>&2', "startup", *command]
        for run in range(1 if name == "owner" else runs + 1):
            start = time.monotonic()
            with process(command, env, stdout=subprocess.PIPE if startup_only else None) as app:
                def mapped():
                    if app.poll() is not None:
                        raise RuntimeError(f"{name} exited before mapping")
                    return next((w for w in windows(msg("-t", "get_tree"))
                                 if w["visible"] and w["pid"] == app.pid), None)

                if name == "owner":
                    wait(lambda: bus.name_has_owner(service))
                else:
                    window = wait(mapped)
                    map_ms = round(1000 * (time.monotonic() - start), 1)
                    timings = startup(app, bus, service, server, start) if startup_only else {}
                    emit(app=name, launch=run, map_ms=map_ms, rect=window["window_rect"], **timings)
                    if startup_only:
                        app.stdout.close()
                        dbus.Interface(bus.get_object(service, "/org/mpris/MediaPlayer2"), MPRIS).Quit(timeout=3)
                        app.wait(timeout=5)
                        continue
                    if run < runs:
                        msg(f'[con_id={window["id"]}] kill')
                        app.wait(timeout=5)
                        continue
                time.sleep(7)  # Let Sportray finish its accelerated fixture replay.
                measure(app.pid, name, "idle", seconds)
                if name != "sportray":
                    obj = bus.get_object(service, "/org/mpris/MediaPlayer2")
                    player = dbus.Interface(obj, MPRIS + ".Player")
                    props = dbus.Interface(obj, dbus.PROPERTIES_IFACE)

                    def position():
                        return int(props.Get(MPRIS + ".Player", "Position"))

                    player.Play()
                    wait(lambda: server.requests and position() > 0)
                    time.sleep(2)
                    before = position()
                    measure(app.pid, name, "playing", seconds)
                    after = position()
                    if after - before < seconds * 800000:
                        raise RuntimeError(f"Playback stalled: {before} -> {after}")
                    emit(app=name, advanced_us=after - before, requests=server.requests)
                if name != "owner":
                    msg("workspace 2")
                    time.sleep(1)
                    if mapped():
                        raise RuntimeError("Window still visible")
                    measure(app.pid, name, "other_workspace", seconds)
                    if name != "sportray" and position() - after < seconds * 800000:
                        raise RuntimeError("Playback stalled on another workspace")
                    if name == "sports" and cycles:
                        soak(app.pid, player, props, msg, mapped, server, cycles, seconds, settle_seconds)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("sports", "sportray", "yakker", "owner"):
        parser.add_argument("--" + name, type=Path, help="executable" if name != "owner"
                            else "Yakker executable for a separate windowless run")
    parser.add_argument("--runs", type=int, default=5, help="mapped launches after warm-up")
    parser.add_argument("--seconds", type=int, default=10, help="seconds per sampling window")
    parser.add_argument("--cycles", type=int, default=0,
                        help="extra background, pause, resume and stop cycles for --sports")
    parser.add_argument("--settle-seconds", type=int, default=0,
                        help="repeat the last stopped sample after this idle period (requires --cycles)")
    parser.add_argument("--startup-only", action="store_true",
                        help="time --sports through readiness and first null-output cursor progress per launch")
    args = parser.parse_args()
    apps = {k: v for k, v in vars(args).items() if isinstance(v, Path)}
    if not apps or args.runs < 1 or args.seconds < 1:
        parser.error("Select at least one executable and positive sampling parameters.")
    if args.startup_only and (set(apps) != {"sports"} or args.cycles):
        parser.error("--startup-only requires --sports alone without cycles.")
    if args.settle_seconds < 0 or (args.settle_seconds and not args.cycles):
        parser.error("A nonnegative idle period requires --cycles.")
    if args.cycles < 0 or (args.cycles and not args.sports):
        parser.error("Use a nonnegative cycle count with --sports.")
    # MPRIS position is relative to the sliding 30-minute rewind buffer.
    if args.cycles and args.seconds > 300:
        parser.error("Use at most 300 seconds per window and increase the cycle count instead.")
    for name, path in apps.items():
        exercise(name, path.resolve(strict=True), args.runs, args.seconds, args.cycles, args.startup_only, args.settle_seconds)
