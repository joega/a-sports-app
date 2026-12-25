"""Exercise the packaged Qt window on private Sway Wayland and Xwayland displays."""
from contextlib import ExitStack
import fcntl
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import tempfile
import time


def require(ok, reason):
    if not ok:
        raise RuntimeError(reason)


def wait(check, reason):
    deadline = time.monotonic() + 10
    while time.monotonic() < deadline:
        result = check()
        if result:
            return result
        time.sleep(.1)
    raise TimeoutError(reason)


def stop(child):
    if child.poll() is None:
        child.terminate()
        try:
            child.wait(timeout=4)
        except subprocess.TimeoutExpired:
            os.killpg(child.pid, signal.SIGKILL)
            child.wait()


def windows(node):
    if node.get("shell"):
        yield node
    for child in node["nodes"] + node["floating_nodes"]:
        yield from windows(child)


def exercise(app, root, stack):
    env = dict(LANG="C.UTF-8", PATH="/usr/bin:/bin", HOME=str(root), XDG_RUNTIME_DIR=str(root),
               XDG_DATA_HOME=str(root / "data"), XDG_CONFIG_HOME=str(root / "config"),
               XDG_STATE_HOME=str(root / "state"), XDG_CACHE_HOME=str(root / "cache"),
               XDG_SESSION_TYPE="wayland", XDG_CURRENT_DESKTOP="sway",
               DBUS_SYSTEM_BUS_ADDRESS=f"unix:path={root}/no-system-bus",
               WLR_BACKENDS="headless", WLR_RENDERER="pixman", LIBGL_ALWAYS_SOFTWARE="1",
               GSETTINGS_BACKEND="memory", QSG_INFO="1")

    def spawn(*args, **kwargs):
        child = subprocess.Popen(args, env=env, cwd=root, start_new_session=True, **kwargs)
        stack.callback(stop, child)
        return child

    def run(*args):
        return subprocess.check_output(args, env=env, cwd=root, timeout=5)

    bus = spawn("dbus-daemon", "--nofork", "--print-address=1", f"--address=unix:path={root}/bus",
                "--config-file=" + str(Path(__file__).resolve().with_name("desktop-bus.conf")),
                stdout=subprocess.PIPE, text=True)
    address = bus.stdout.readline().strip()
    require(address.startswith(f"unix:path={root}/bus,"), "Private bus unavailable")
    env["DBUS_SESSION_BUS_ADDRESS"] = address
    config = root / "sway.conf"
    config.write_text('output * mode 1366x920\nxwayland force\n'
                      'exec env > "$XDG_RUNTIME_DIR/displays"\n')
    sway = spawn("sway", "-c", config)
    ipc = root / f"sway-ipc.{os.getuid()}.{sway.pid}.sock"
    displays = root / "displays"

    def ready():
        require(sway.poll() is None, "Private Sway exited")
        if ipc.is_socket() and displays.exists():
            values = dict(line.split("=", 1) for line in displays.read_text().splitlines())
            if all(values.get(k) for k in ("WAYLAND_DISPLAY", "DISPLAY", "SWAYSOCK")):
                return values

    values = wait(ready, "No private Sway displays")
    wayland = values["WAYLAND_DISPLAY"]
    require(values["SWAYSOCK"] == str(ipc) and re.fullmatch(r"wayland-\d+", wayland)
            and (root / wayland).is_socket() and re.fullmatch(r":\d+", values["DISPLAY"]),
            "Refusing unexpected display addresses")
    env.update(SWAYSOCK=str(ipc), WAYLAND_DISPLAY=wayland, DISPLAY=values["DISPLAY"])

    def msg(*args):
        require(sway.poll() is None and ipc.is_socket(), "Lost private Sway")
        return json.loads(run("swaymsg", "-s", ipc, "-r", *args))

    shortcut = root / "compact-x11"
    run("c++", "-std=c++17", Path(__file__).resolve().with_name("compact_x11.cpp"),
        "-lX11", "-o", shortcut)
    outputs = msg("-t", "get_outputs")
    require(len(outputs) == 1 and outputs[0]["name"].startswith("HEADLESS-"), "Non-headless Sway")
    profile = root / "config/a-sports-app/live/profile.json"
    profile.parent.mkdir(parents=True)
    profile_lock = profile.with_suffix(".json.lock")
    recorder_lock = root / "data/a-sports-app/dvr/recordings.lock"

    def recorder_owned():
        # The inode persists between launches. Ownership is an advisory flock.
        with recorder_lock.open("rb") as file:
            try:
                fcntl.flock(file, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                return True
        return False

    for platform, shell, view in (("wayland", "xdg_shell", "library"),
                                  ("xcb", "xwayland", "library"),
                                  ("xcb", "xwayland", "compact")):
        env["QT_QPA_PLATFORM"] = platform
        profile.write_text(json.dumps(dict(version=1, settings=dict(enabledLeagues=[], alerts=False,
                                                                   background=True))))
        player = spawn(app, "--mode", "live", "--view", view, "--null-output")

        def window():
            require(player.poll() is None, f"{platform} app exited early")
            return next((w for w in windows(msg("-t", "get_tree"))
                         if w["pid"] == player.pid and w["shell"] == shell
                         and w["name"] == "A Sports App" and w["focused"]), None)

        def geometry(label, predicate):
            def check():
                node = window()
                if node and predicate(node):
                    return node
            node = wait(check, f"{platform} {label} geometry not reached")
            # Sample the interior of this private window, excluding borders and decorations.
            rect = node["rect"]
            region = f'{rect["x"] + 40},{rect["y"] + 40} 380x220'

            def painted():
                frame = run("grim", "-t", "ppm", "-g", region, "-")
                pixels = frame.split(b"\n", 3)[-1]
                return (len(pixels) == 380 * 220 * 3
                        and len({pixels[i:i + 3] for i in range(0, len(pixels), 51)}) >= 64)

            wait(painted, f"{platform} {label} has no painted content")
            print(platform, label, rect, node["window_rect"], flush=True)
            return node

        def action(node, command):
            result = msg(f'[con_id={node["id"]}] {command}')
            require(result and all(r["success"] for r in result), result)

        tiled = geometry("tiled", lambda n: n["type"] == "con" and n["rect"]["width"] == 1366)
        wait(lambda: profile_lock.exists() and recorder_lock.exists() and recorder_owned(),
             "No profile or DVR lock")

        def switch_size():
            time.sleep(.5)
            focused = window()
            require(focused, "Lost focus")
            if platform == "xcb":
                run(shortcut, str(focused["window"]))
            else:
                run("wtype", "-s", "200", "-M", "ctrl", "-s", "100",
                    "-k", "e", "-s", "100", "-m", "ctrl", "-s", "100")
            time.sleep(.5)

        def compact(node):
            return (node["type"] == "floating_con" and node["window_rect"]["width"] == 480
                    and node["window_rect"]["height"] == 480)

        action(tiled, "floating enable")
        time.sleep(.5)
        if view == "compact":
            target = geometry("compact", compact)
        else:
            # Check for cumulative frame growth, then resize manually to catch
            # implementations that only remember the first window geometry.
            target = tiled
            for width, height in ((960, 720), (1050, 820)):
                action(target, f"resize set width {width} px height {height} px")
                target = geometry("floating", lambda n: n["type"] == "floating_con"
                                  and n["rect"]["width"] == width)
                expected = target["window_rect"]
                for _ in range(2):
                    switch_size()
                    geometry("compact", compact)
                    switch_size()
                    target = geometry("restored", lambda n: n["type"] == "floating_con"
                                      and n["window_rect"]["height"] >= 560)
                    actual = target["window_rect"]
                    require(all(actual[k] == expected[k] for k in ("width", "height")),
                            f"{platform} client drifted from {expected} to {actual}")
        owners = run("gdbus", "call", "--session", "--dest", "org.freedesktop.DBus",
                     "--object-path", "/org/freedesktop/DBus", "--method",
                     "org.freedesktop.DBus.ListNames")
        require(b"StatusNotifierWatcher" not in owners, "Unexpected tray watcher")
        if view == "compact":
            # A manual resize should change only the small window. Switch twice
            # to catch stale sizes, decoration drift, and an accidental reset.
            for height in (413, 414, 390):
                action(target, f"resize set width 480 px height {height} px")
                target = geometry(f"responsive {height}", lambda n: n["window_rect"]["width"] == 480
                                  and n["window_rect"]["height"] == height)
            switch_size()
            geometry("full from intermediate size", lambda n: n["window_rect"]["height"] >= 560)
            switch_size()
            target = geometry("intermediate restored", lambda n: n["window_rect"]["width"] == 480
                              and n["window_rect"]["height"] == 390)
            action(target, "resize set width 480 px height 320 px")
            def mini(node):
                return node["window_rect"]["width"] == 480 and node["window_rect"]["height"] == 320

            target = geometry("mini", mini)
            switch_size()
            geometry("full", lambda n: n["window_rect"]["height"] >= 560)
            switch_size()
            target = geometry("mini restored", mini)
        action(target, "kill")  # Sway sends xdg_toplevel.close or WM_DELETE_WINDOW.
        require(player.wait(timeout=10) == 0, "Window close failed")
        wait(lambda: not profile_lock.exists() and not recorder_owned(), "Lock left behind")
        require(json.loads(profile.read_text())["settings"]["background"] is True,
                "Background preference changed")
        if view == "compact":
            require(json.loads(profile.with_name("compact-size.json").read_text()) == [480, 320],
                    "Compact size was not saved")
        print(platform, "tray absent, closed and released both locks")


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    with tempfile.TemporaryDirectory(prefix="win-") as tmp, ExitStack() as stack:
        exercise(Path(sys.argv[1]).resolve(strict=True), Path(tmp).resolve(), stack)
