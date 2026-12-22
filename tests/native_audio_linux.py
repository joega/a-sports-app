"""Exercise an extracted Linux helper on private, monitored virtual outputs."""
import array
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import time

from output_linux import eventually, timeout


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def exercise(helper, root, children):
    # No inherited client settings, host bus, ALSA definitions or hardware monitors.
    socket = root / "pulse/native"
    require(len(os.fsencode(socket)) < 108, "Use a shorter TMPDIR for Unix sockets")
    empty = root / "empty.conf"
    empty.write_text("")
    env = dict(PATH="/usr/bin:/bin", HOME=str(root), XDG_RUNTIME_DIR=str(root),
               PIPEWIRE_RUNTIME_DIR=str(root), PULSE_SERVER=f"unix:{socket}",
               DBUS_SYSTEM_BUS_ADDRESS=f"unix:path={root}/no-system-bus",
               ALSA_CONFIG_PATH=str(empty), PULSE_CLIENTCONFIG=str(empty))

    def start(*args, **kwargs):
        process = subprocess.Popen(args, env=env, cwd=root, **kwargs)
        children.append(process)
        return process

    def pulse(*args):
        return subprocess.check_output(["pactl", *args], env=env, cwd=root,
                                       text=True, timeout=4).strip()

    def listing(kind):
        return json.loads(pulse("-f", "json", "list", kind))

    bus = start("dbus-daemon", "--nofork", "--print-address=1", f"--address=unix:path={root}/bus",
                "--config-file=" + str(Path(__file__).resolve().with_name("desktop-bus.conf")),
                stdout=subprocess.PIPE, text=True)
    address = bus.stdout.readline().strip()
    require(address.startswith(f"unix:path={root}/bus,"), "Private session bus failed")
    env["DBUS_SESSION_BUS_ADDRESS"] = address
    start("pipewire")
    eventually(lambda: (root / "pipewire-0").is_socket())
    start("wireplumber", "-p", "policy")
    start("pipewire-pulse")
    eventually(socket.is_socket)
    require(pulse("info").splitlines()[0].endswith(str(socket)), "Unexpected Pulse server")
    names = {"first", "second"}
    modules = {}
    for name in sorted(names):
        modules[name] = pulse("load-module", "module-null-sink", f"sink_name={name}",
                              f"sink_properties=device.description={name}")

    def graph():
        sinks = listing("sinks")
        require(not listing("cards"), "Hardware present in private graph")
        require(len(sinks) == len(names) and {s["name"] for s in sinks} == names
                and all(s["properties"].get("factory.name") == "support.null-audio-sink"
                        for s in sinks), "Unexpected sink or backend")
        return {s["name"]: s["index"] for s in sinks}

    eventually(lambda: {s["name"] for s in listing("sinks")} == names)
    graph()
    pulse("set-default-sink", "first")
    player = start(helper, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
    serial = 0

    def command(op, **fields):
        nonlocal serial
        serial += 1
        print(json.dumps(dict(v=1, id=serial, op=op, **fields)), file=player.stdin, flush=True)
        while True:
            frame = json.loads(player.stdout.readline())
            require(frame["ok"], frame.get("error"))
            if frame["id"] == serial:
                return frame

    def scan():
        frame = command("outputs")
        while frame.get("output", {}).get("busy", True):
            frame = json.loads(player.stdout.readline())
            require(frame["ok"] and frame["id"] == 0, "Unexpected scan event")
        devices = frame["output"]["devices"]
        require(len(devices) == len(names) and {d["name"] for d in devices} == names,
                "Helper reported unexpected outputs")
        return {d["name"]: d["id"] for d in devices}

    def audible(name):
        index = graph()[name]
        eventually(lambda: [i["sink"] for i in listing("sink-inputs")] == [index])
        # Open a fresh monitor after each route change to exclude previous buffers.
        monitor = start("parec", "--raw", "--format=s16ne", "--channels=1", "--rate=48000",
                        "--latency-msec=50", f"--device={name}.monitor", stdout=subprocess.PIPE)
        samples = array.array("h")
        samples.frombytes(monitor.stdout.read(48000))
        monitor.terminate()
        monitor.wait(timeout=3)
        require(len(samples) == 24000 and sum(abs(s) > 32 for s in samples) > 480,
                f"No sustained signal on {name}")
        print(f"{name}.monitor: 500 ms captured, peak {max(map(abs, samples))}/32768")

    command("hello")
    command("volume", volume=0.5)
    devices = scan()
    require(devices["first"] != devices["second"] and all(devices.values()), "Invalid IDs")
    # Bind to a verified device even on the first open. Never try an implicit fallback.
    selected = command("output", outputId=devices["first"])
    require(selected["output"]["selected"] == devices["first"], "Initial selection failed")
    require(not listing("sink-inputs"), "Unexpected initial playback")
    require(command("play")["playing"], "Playback failed")
    audible("first")
    switched = command("output", outputId=devices["second"])
    require(switched["playing"] and switched["output"]["selected"] == devices["second"],
            "Output change failed")
    audible("second")
    require(pulse("get-default-sink") == "first", "Selection changed the server default")
    paused = command("pause")
    eventually(lambda: not listing("sink-inputs"))
    time.sleep(0.2)
    require(not paused["playing"] and paused["positionMs"] > 0
            and command("hello")["positionMs"] == paused["positionMs"], "Pause failed")
    require(command("play")["playing"], "Resume failed")
    audible("second")
    pulse("unload-module", modules["first"])
    names.remove("first")
    eventually(lambda: {s["name"] for s in listing("sinks")} == names)
    graph()
    stale = command("output", outputId=devices["first"])
    require(stale["playing"] and stale["output"]["error"]
            and stale["output"]["selected"] == devices["second"], "Stale route rollback failed")
    audible("second")
    require(scan() == {"second": devices["second"]}, "Stale output still listed")
    stopped = command("stop")
    require(not stopped["playing"] and stopped["positionMs"] == 0, "Stop failed")
    eventually(lambda: not listing("sink-inputs") and not listing("source-outputs"))
    command("quit")
    require(player.wait(timeout=3) == 0, "Helper exit failed")


if __name__ == "__main__":
    signal.signal(signal.SIGALRM, timeout)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    with tempfile.TemporaryDirectory(prefix="pcm-") as tmp:
        children = []
        try:
            signal.alarm(35)
            exercise(Path(sys.argv[1]).resolve(strict=True), Path(tmp).resolve(), children)
        finally:
            signal.alarm(0)
            for child in reversed(children):
                if child.poll() is None:
                    child.terminate()
                    try:
                        child.wait(timeout=2)
                    except subprocess.TimeoutExpired:
                        child.kill()
                        child.wait()
    print("Verified private native playback, switching, pause, resume, rollback, stop and exit.")
