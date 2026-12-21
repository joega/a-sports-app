"""Opt-in native PulseAudio routing test using private PipeWire null sinks."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import threading
import time


def eventually(check):
    deadline = time.monotonic() + 6
    while time.monotonic() < deadline:
        result = check()
        if result:
            return result
        time.sleep(0.05)
    raise TimeoutError("Timed out waiting for private audio server")


def exercise(helper, root, children):
    # Keep the entire audio graph private. The policy-only WirePlumber
    # profile has no hardware monitors, and ALSA fallback sees no devices.
    env = dict(PATH=os.environ["PATH"], HOME=str(root), XDG_RUNTIME_DIR=str(root),
               PIPEWIRE_RUNTIME_DIR=str(root), PULSE_SERVER=f"unix:{root}/pulse/native",
               ALSA_CONFIG_PATH=str(root / "empty.conf"))
    (root / "empty.conf").touch()

    def start(*args, **kwargs):
        process = subprocess.Popen(args, env=env, **kwargs)
        children.append(process)
        return process

    def pulse(*args):
        return subprocess.check_output(["pactl", *args], env=env, text=True, timeout=4).strip()

    def sinks():
        return {s["name"]: s["index"] for s in json.loads(pulse("-f", "json", "list", "sinks"))}

    def routed(name):
        def connected():
            inputs = json.loads(pulse("-f", "json", "list", "sink-inputs"))
            return len(inputs) == 1 and inputs[0]["sink"] == sinks().get(name)
        eventually(connected)

    bus = start("dbus-daemon", "--nofork", "--print-address=1",
                "--config-file=" + str(Path(__file__).with_name("desktop-bus.conf")),
                stdout=subprocess.PIPE, text=True)
    env["DBUS_SESSION_BUS_ADDRESS"] = bus.stdout.readline().strip()
    start("pipewire")
    eventually(lambda: (root / "pipewire-0").is_socket())
    start("wireplumber", "-p", "policy")
    start("pipewire-pulse")
    eventually(lambda: (root / "pulse/native").is_socket())
    modules = {}
    for name in ("first", "second"):
        modules[name] = pulse("load-module", "module-null-sink", f"sink_name={name}",
                              f"sink_properties=device.description={name}")
    eventually(lambda: set(sinks()) == set(modules))
    pulse("set-default-sink", "first")

    player = start(helper, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
    serial = 0

    def command(op, **fields):
        nonlocal serial
        serial += 1
        print(json.dumps(dict(v=1, id=serial, op=op, **fields)), file=player.stdin, flush=True)
        while True:
            frame = json.loads(player.stdout.readline())
            assert frame["ok"], frame.get("error")
            if frame["id"] == serial:
                return frame

    def scan():
        frame = command("outputs")
        while frame.get("output", {}).get("busy", True):
            frame = json.loads(player.stdout.readline())
            assert frame["id"] == 0
        return {d["name"]: d["id"] for d in frame["output"]["devices"]}

    command("hello")
    command("volume", volume=0)
    devices = scan()
    assert set(devices) == set(modules), "Unexpected audio graph"
    assert command("output", outputId="unlisted")["output"]["error"]
    idle = command("output", outputId=devices["first"])
    assert not idle["playing"] and idle["output"]["selected"] == devices["first"]
    assert not json.loads(pulse("-f", "json", "list", "sink-inputs"))
    assert command("play")["playing"]
    routed("first")
    assert scan() == devices
    for name in ("second", "first", "second"):
        frame = command("output", outputId=devices[name])
        assert frame["playing"] and frame["output"]["selected"] == devices[name]
        routed(name)
    assert pulse("get-default-sink") == "first"
    command("quit")
    assert player.wait(timeout=3) == 0

    # Exercise the separate live supervisor and paused rewind path against
    # the same native graph. A single request stays open across all changes.
    requests = []
    stop = threading.Event()

    class Station(BaseHTTPRequestHandler):
        def do_GET(self):
            requests.append(self.path)
            data = (Path(__file__).resolve().parents[1] / "audio/ballpark.mp3").read_bytes()
            self.send_response(200)
            self.send_header("Content-Type", "audio/mpeg")
            self.end_headers()
            self.wfile.write(data)
            stop.wait(30)

    with ThreadingHTTPServer(("127.0.0.1", 0), Station) as server:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        env["A_SPORTS_APP_WEEI_URL"] = f"http://127.0.0.1:{server.server_port}/fixture"
        player = start(helper, "--live", stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
        serial = 0
        assert "output" not in command("hello")
        command("volume", volume=0)
        devices = scan()
        assert set(devices) == set(modules)
        command("tune", generation=1, stationId="weei-fm")
        routed("first")
        eventually(lambda: command("hello")["positionMs"] > 0)
        # An output-clock delay must hold the cursor even with this bursty
        # station, then resume on the same stream and sink.
        hold = command("syncDelay", outputId="", delayMs=1200)
        assert hold["syncing"] and not hold["playing"]
        time.sleep(0.15)
        assert command("hello")["positionMs"] == hold["positionMs"]
        eventually(lambda: command("hello")["positionMs"] > hold["positionMs"])
        paused = command("pause")["positionMs"]

        def switch(device, delay=0):
            frame = command("output", outputId=device, delayMs=delay)
            while frame.get("output", {}).get("busy", True):
                frame = json.loads(player.stdout.readline())
            assert frame["state"] == "paused" and frame["positionMs"] == paused
            return frame["output"]

        assert switch(devices["second"], 700)["selected"] == devices["second"]
        routed("second")
        # Remove a previously listed target between discovery and selection.
        pulse("unload-module", modules["first"])
        eventually(lambda: "first" not in sinks())
        state = switch(devices["first"], 1500)
        assert state["error"] and state["selected"] == devices["second"]
        routed("second")
        assert set(scan()) == {"second"}
        assert switch("")["selected"] == ""
        routed("second")
        command("play")
        eventually(lambda: command("hello")["positionMs"] > paused)
        command("quit")
        assert player.wait(timeout=3) == 0
        stop.set()
        server.shutdown()
        assert requests == ["/fixture"]
    print("Verified native routing, radio delay, stale-device rollback and return to system default.")


def timeout(*_):
    raise TimeoutError("Native output test stalled")


if __name__ == "__main__":
    signal.signal(signal.SIGALRM, timeout)
    with tempfile.TemporaryDirectory(prefix="sports-output-") as tmp:
        processes = []
        try:
            signal.alarm(35)
            exercise(Path(sys.argv[1]).resolve(strict=True), Path(tmp), processes)
        finally:
            signal.alarm(0)
            for child in reversed(processes):
                if child.poll() is None:
                    child.terminate()
                    try:
                        child.wait(timeout=2)
                    except subprocess.TimeoutExpired:
                        child.kill()
                        child.wait()
