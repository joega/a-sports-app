#!/usr/bin/env python3
"""Exercise the optional Linux popup against the real app on a private desktop.

Uses the same dependencies and loopback fixture as endurance_desktop.py.
No shell plugin installation, live profiles, remote stations or speakers.
"""
from contextlib import contextmanager, ExitStack
import datetime as dt
import os
from unittest.mock import patch
import json
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
import threading
import time
import dbus

from endurance_desktop import bench, LoopbackServer, Station, helper, schedule


@contextmanager
def desktop(exe, widget_first=False, tray=False):
    with tempfile.TemporaryDirectory() as tmp, ExitStack() as stack:
        root = Path(tmp)
        env, msg, bus = bench.desktop(root, stack)
        server = stack.enter_context(LoopbackServer(Station))
        server.requests = server.active = 0
        server.lock = threading.Lock()
        threading.Thread(target=server.serve_forever, daemon=True).start()
        stack.callback(server.shutdown)
        url = f"http://127.0.0.1:{server.server_port}/fixture.mp3"
        env.update(A_SPORTS_APP_WEEI_URL=url, A_SPORTS_APP_WBZ_URL=url)
        profile = root / "config/a-sports-app/live/profile.json"
        profile.parent.mkdir(parents=True)
        profile.write_text(json.dumps(dict(version=1, settings=dict(enabledLeagues=[], alerts=False, rewindMinutes=0))))
        library = root / "data/a-sports-app/dvr"
        library.mkdir(parents=True)
        later = dt.datetime.now(dt.timezone.utc) + dt.timedelta(days=1)
        fixture = dict(schedule(later, 15, url), label="Morning radio", stationName="98.5 The Sports Hub")
        with patch.dict(os.environ, env, clear=True), helper(exe.with_name("a-sports-audio"), library, strict=True) as recorder:
            recorder.dvr("schedule", schedule=fixture)
        args = [exe, "--mode", "live", "--null-output"]
        if tray:
            # Model the tray host on this private bus. No real bar, audio
            # server or desktop session is touched.
            bus.request_name("org.kde.StatusNotifierWatcher")
        if widget_first:
            args.append("--widget-first")
        else:
            args.extend(["--view", "radio"])
        stack.enter_context(bench.process(args, env))
        service = bench.MPRIS + ".ASportsApp"
        path = root / "a-sports-radio-v1"
        bench.wait(lambda: bus.name_has_owner(service) and path.is_socket())
        obj = bus.get_object(service, "/org/mpris/MediaPlayer2")
        player = dbus.Interface(obj, bench.MPRIS + ".Player")
        sock = stack.enter_context(socket.socket(socket.AF_UNIX))
        sock.connect(str(path))
        sock.settimeout(8)
        stream = stack.enter_context(sock.makefile("rb"))
        state = {}

        def send(action, **args):
            sock.sendall(json.dumps(dict(action=action, **args)).encode() + b"\n")

        def until(test):
            deadline = time.monotonic() + 12
            while not test(state):
                row = stream.readline(262145)
                assert time.monotonic() < deadline and row.endswith(b"\n")
                assert b"fixture.mp3" not in row and b"streamUrl" not in row and tmp.encode() not in row
                state.update(json.loads(row))
            return state

        yield env, stack, player, server, send, until


def visible(env):
    tree = subprocess.check_output(["swaymsg", "-s", env["SWAYSOCK"], "-t", "get_tree", "-r"],
                                   env=env, timeout=4)
    return b'a-sports-app' in tree


def widget_startup(exe):
    with desktop(exe, widget_first=True, tray=True) as (env, _, player, server, send, until):
        assert not visible(env)
        args = [exe, "--mode", "live", "--null-output"]
        subprocess.run([*args, "--widget-first"], env=env, timeout=6, check=True)
        send("open")
        until(lambda s: s.get("detail", {}).get("available"))
        send("station", id="wbz-fm")
        until(lambda s: s["bar"]["id"] == "wbz-fm")
        player.Play()
        until(lambda s: s["detail"]["liveOnly"])
        scores(env, server)
        player.Pause()
        until(lambda s: s["bar"]["state"] == "paused" and s["time"]["end"] >= 5)
        assert not visible(env), "Widget interaction raised a tiled window"
        player.Stop()
        subprocess.run(args, env=env, timeout=6, check=True)
        bench.wait(lambda: visible(env))
        print("Quiet login, duplicate login, score checks, tuning, pause and explicit launcher passed.")
    with desktop(exe, widget_first=True) as (env, _, _, server, _, _):
        assert not visible(env)
        time.sleep(4.5)
        assert visible(env) and not server.requests
        print("Without a tray the app opened visibly and did not start playback.")


def scores(env, server):
    path = Path(env["XDG_RUNTIME_DIR"]) / "a-sports-scores-v1"
    with socket.socket(socket.AF_UNIX) as client:
        client.settimeout(5)
        client.connect(str(path))
        with client.makefile("rb") as stream:
            def read():
                line = stream.readline(262145)
                assert line.endswith(b"\n") and b"fixture.mp3" not in line and b"streamUrl" not in line
                return json.loads(line)

            def wait_for(key):
                for _ in range(16):
                    data = read()
                    if key in data:
                        return data[key]
                raise AssertionError(key)

            assert list(read()) == ["bar"]
            for _ in range(3):
                client.sendall(b'{"action":"open"}\n')
                board = wait_for("board")
                assert board["scope"] == "following" and not board["leagues"]
                client.sendall(b'{"action":"badges","ids":["nhl:6","mlb:2","../missing"]}\n')
                marks = wait_for("marks")
                assert set(marks) == {"nhl:6", "mlb:2"}
                assert all(mark.startswith("iVBORw0KGgo") for mark in marks.values())
                client.sendall(b'{"action":"close"}\n')
            assert server.active == 1 and server.requests == 1


def exercise(exe):
    with desktop(exe) as (env, _, player, server, send, until):
        state = until(lambda s: "bar" in s)
        assert list(state) == ["bar"]
        send("open")
        until(lambda s: s.get("detail", {}).get("available") and "library" in s and "directory" in s)
        assert state["library"]["schedules"][0]["title"] == "Morning radio"
        assert state["library"]["schedules"][0]["date"]
        assert len(state["directory"]["rows"]) > 50
        send("station", id="wbz-fm")
        until(lambda s: s["bar"]["id"] == "wbz-fm")
        assert state["bar"]["logo"].startswith("iVBOR")
        favorite = state["detail"]["favorite"]
        send("favorite", id="wbz-fm")
        until(lambda s: s["detail"]["favorite"] != favorite)
        send("sleep", minutes=15)
        until(lambda s: s["detail"]["sleep"] > 0)
        send("sleep", minutes=0)
        until(lambda s: not s["detail"]["sleep"])
        send("mute")
        until(lambda s: s["detail"]["muted"])
        send("mute")
        until(lambda s: not s["detail"]["muted"])
        assert not server.requests
        player.Play()
        until(lambda s: s["detail"]["liveOnly"])
        scores(env, server)
        player.Pause()
        until(lambda s: s["bar"]["state"] == "paused" and s["time"]["end"] >= 2)
        send("live")
        until(lambda s: s["detail"]["liveOnly"])
        send("close")
        send("open")
        send("record", id="weei-fm", minutes=15)  # stale selection
        send("record", id="wbz-fm", minutes=15)
        until(lambda s: s["detail"]["recording"] and not s["detail"]["busy"])
        job = state["detail"]["recording"]
        time.sleep(3)
        player.Stop()
        until(lambda s: s["bar"]["state"] == "idle")
        assert state["bar"]["active"] == 1 and server.requests == 2
        send("stopRecord", id=job)
        until(lambda s: not s["detail"]["busy"] and s["library"]["recordings"][0]["playable"]
              and not s["bar"]["active"])
        send("saved", id=job, kind="recording")
        until(lambda s: s["bar"]["saved"] and s["bar"]["state"] == "playing")
        player.Stop()
        until(lambda s: s["bar"]["state"] == "idle")
        assert server.requests == 2
        print("Passed concurrent scores, badges, station, favorites, sleep, mute, Live only, pause, Go live, reopen, capture and saved playback.")


if __name__ == "__main__":
    binary = Path(sys.argv[1]).resolve(strict=True)
    widget_startup(binary)
    exercise(binary)
