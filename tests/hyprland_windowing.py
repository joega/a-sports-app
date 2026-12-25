"""Exercise compact placement under a private Hyprland, as in Yakker's desktop tests."""
from contextlib import ExitStack
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import time

from linux_windowing import require, stop, wait


def exercise(app, root, stack):
    env = dict(LANG="C.UTF-8", PATH="/usr/bin:/bin", HOME=str(root), XDG_RUNTIME_DIR=str(root),
               XDG_DATA_HOME=str(root / "data"), XDG_CONFIG_HOME=str(root / "config"),
               XDG_STATE_HOME=str(root / "state"), XDG_CACHE_HOME=str(root / "cache"),
               XDG_SESSION_TYPE="wayland", XDG_CURRENT_DESKTOP="Hyprland", QT_QPA_PLATFORM="wayland",
               DBUS_SYSTEM_BUS_ADDRESS=f"unix:path={root}/no-system-bus",
               GSETTINGS_BACKEND="memory", LIBGL_ALWAYS_SOFTWARE="1")

    def spawn(*args, **kwargs):
        child = subprocess.Popen(args, env=env, cwd=root, start_new_session=True, **kwargs)
        stack.callback(stop, child)
        return child

    def run(*args):
        return subprocess.check_output(args, env=env, cwd=root, timeout=5)

    def bus(directory):
        server = spawn("dbus-daemon", "--nofork", "--print-address=1", f"--address=unix:path={directory}/bus",
                       "--config-file=" + str(Path(__file__).resolve().with_name("desktop-bus.conf")),
                       stdout=subprocess.PIPE, text=True)
        address = server.stdout.readline().strip()
        require(address.startswith(f"unix:path={directory}/bus,"), "Private bus unavailable")
        env["DBUS_SESSION_BUS_ADDRESS"] = address

    # Hyprland needs a parent with DMA-BUF support. Isolate both displays
    # and buses, including the helper commands sent to the nested session.
    bus(root)
    prefix = Path(os.getenv("KWIN_PREFIX", "/usr")).resolve()
    parent = root / "wayland-1"
    kwin = spawn("env", f"LD_LIBRARY_PATH={prefix}/lib", f"XDG_DATA_DIRS={prefix}/share:/usr/share",
                 f"QT_PLUGIN_PATH={prefix}/lib/qt6/plugins", f"QML_IMPORT_PATH={prefix}/lib/qt6/qml",
                 "XDG_CURRENT_DESKTOP=KDE", prefix / "bin/kwin_wayland", "--virtual",
                 "--width", "1280", "--height", "900", "--socket", parent.name)
    wait(lambda: parent.is_socket(), "Private KWin display unavailable")
    require(kwin.poll() is None, "Private KWin exited")
    runtime = root / "nested"
    runtime.mkdir(mode=0o700)
    config = root / "test.lua"
    config.write_text('hl.monitor({output="",mode="1280x900@60",position="auto",scale=1})\n'
                      'hl.config({animations={enabled=false}})\n')
    bus(runtime)
    env.update(XDG_RUNTIME_DIR=str(runtime), WAYLAND_DISPLAY=str(parent),
               XDG_CURRENT_DESKTOP="Hyprland", QT_QPA_PLATFORM="wayland",
               AQ_BACKENDS="wayland", HYPRLAND_NO_SD_NOTIFY="1", HYPRLAND_NO_RT="1")
    server = spawn("Hyprland", "--config", config)

    def display():
        require(server.poll() is None, "Private Hyprland exited")
        sockets = list(runtime.glob("hypr/*/.socket.sock"))
        displays = [p for p in runtime.glob("wayland-*") if p.is_socket()]
        if len(sockets) == len(displays) == 1 and sockets[0].is_socket():
            return sockets[0], displays[0]

    ipc, wayland = wait(display, "Missing private Hyprland sockets")
    env.update(HYPRLAND_INSTANCE_SIGNATURE=ipc.parent.name, WAYLAND_DISPLAY=wayland.name)

    def ctl(*args):
        require(server.poll() is None and ipc.is_socket() and wayland.is_socket(), "Lost private Hyprland")
        return run("hyprctl", *args).strip()

    profile = root / "config/a-sports-app/live/profile.json"
    profile.parent.mkdir(parents=True)
    profile.write_text(json.dumps(dict(version=1, settings=dict(enabledLeagues=[], alerts=False))))
    size = profile.with_name("compact-size.json")
    preferences = profile.with_name("window.json")
    preferences.write_text(json.dumps(dict(launchMode="compact", lastCompact=False, compactOnTop=False)))

    def window():
        require(player.poll() is None, "App exited early")
        return next((c for c in json.loads(ctl("-j", "clients"))
                     if c["pid"] == player.pid and c["title"] == "A Sports App" and c["mapped"]), None)

    def check(label, floating, dimensions=None):
        def ready():
            client = window()
            if client and client["floating"] == floating and (not dimensions or client["size"] == dimensions):
                return client
        try:
            client = wait(ready, label)
        except TimeoutError:
            client = window()
            if client:
                print("Unexpected geometry", client["size"], client["floating"], flush=True)
            raise
        print("Hyprland", label, client["size"], client["floating"], flush=True)

    def toggle():
        require(json.loads(ctl("-j", "activewindow")).get("pid") == player.pid, "Lost focus")
        run("wtype", "-s", "200", "-M", "ctrl", "-s", "100", "-k", "e", "-s", "100", "-m", "ctrl")
        time.sleep(.35)

    def dispatch(op):
        require(ctl("dispatch", 'hl.dsp.window.' + op) == b"ok", op)

    def close():
        dispatch("close()")
        require(player.wait(timeout=8) == 0, "Window close failed")

    player = spawn(app, "--mode", "live", "--view", "library", "--null-output")
    check("explicit full view overrides compact preference", False)
    toggle()
    check("compact", True, [480, 480])
    dispatch("resize({x=480,y=320,relative=false})")
    check("mini", True, [480, 320])
    wait(lambda: size.exists() and json.loads(size.read_text()) == [480, 320], "Missing mini preference")
    toggle()
    check("restored tile", False)
    dispatch('float({action="on"})')
    dispatch("resize({x=930,y=680,relative=false})")
    check("user float", True, [930, 680])
    toggle()
    check("preferred mini", True, [480, 320])
    toggle()
    check("preserved user float", True, [930, 680])
    close()

    player = spawn(app, "--mode", "live", "--null-output")
    check("direct launch", True, [480, 320])
    toggle()
    check("tiled after direct launch", False)
    toggle()
    check("second compact entry", True, [480, 320])
    dispatch('float({action="off"})')
    check("user tile", False)
    time.sleep(.8)  # Let the debounced preference write run.
    require(json.loads(size.read_text()) == [480, 320], "Tile overwrote compact size")
    close()
    require(json.loads(size.read_text()) == [480, 320], "Close saved a tile")

    player = spawn(app, "--mode", "live", "--null-output")
    check("reopen before quick re-tile", True, [480, 320])
    time.sleep(.25)
    dispatch('float({action="off"})')
    check("immediate re-tile", False)
    close()
    require(json.loads(size.read_text()) == [480, 320], "Immediate close saved a tile")

    preferences.write_text(json.dumps(dict(launchMode="last", lastCompact=True, compactOnTop=True)))
    player = spawn(app, "--mode", "live", "--null-output")
    check("remembered compact mode", True, [480, 320])
    require(not window()["pinned"], "Stay on top must not pin across Hyprland workspaces")
    toggle()
    check("switch back to full", False)
    close()
    require(not json.loads(preferences.read_text())["lastCompact"], "Failed to remember full mode")


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    with tempfile.TemporaryDirectory(prefix="hypr-") as tmp, ExitStack() as stack:
        exercise(Path(sys.argv[1]).resolve(strict=True), Path(tmp).resolve(), stack)
