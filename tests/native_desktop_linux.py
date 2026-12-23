"""Exercise an extracted Linux live app with private MPRIS and notifications."""
from contextlib import contextmanager
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import select
import shlex
import signal
import subprocess
import sys
import tempfile
import threading
import time

import dbus
import dbus.service
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib

HERE = Path(__file__).resolve().parent
ROOT = "org.mpris.MediaPlayer2"
PLAYER = ROOT + ".Player"
SERVICE = ROOT + ".ASportsApp"
NOTIFY = "org.freedesktop.Notifications"


class Notifications(dbus.service.Object):
    def __init__(self, bus):
        super().__init__(bus, "/org/freedesktop/Notifications")
        self.receipts = []
        self.early_action = None

    @dbus.service.method(NOTIFY, in_signature="susssasa{sv}i", out_signature="u")
    def Notify(self, app, replaces, icon, title, body, actions, hints, timeout):
        self.receipts.append((app, title, body, actions))
        if self.early_action:
            self.ActionInvoked(42, actions[actions.index(self.early_action) - 1])
        return 42

    @dbus.service.signal(NOTIFY, signature="us")
    def ActionInvoked(self, identifier, action):
        pass


def build_fixture(home):
    def config(*args):
        return subprocess.check_output(["pkg-config", "--define-prefix", *args], text=True).strip()

    source = HERE / "native_desktop_fixture.cpp"
    plugins = home / "plugins/generic"
    plugins.mkdir(parents=True)
    (home / "fixture.json").write_text('{"Keys":["sportsfixture"]}')
    moc = Path(config("--variable=libexecdir", "Qt6Core")) / "moc"
    flags = shlex.split(config("--cflags", "Qt6Gui", "Qt6Qml"))
    libs = shlex.split(config("--libs", "Qt6Gui", "Qt6Qml"))
    subprocess.run([moc, *flags, "-I", home, source, "-o", home / source.with_suffix(".moc").name],
                   check=True)
    subprocess.run(["c++", "-std=c++17", "-shared", "-fPIC", *flags, "-I", home, source,
                    *libs, "-o", plugins / "libfixture.so"], check=True)


@contextmanager
def launch(app, home, env, bus, *extra):
    child = subprocess.Popen([app, "--mode", "live", "--view", "radio", "--null-output", *extra],
                             cwd=home, env=env, start_new_session=True, stdout=subprocess.PIPE, bufsize=0)

    def wait(check, label):
        deadline = time.monotonic() + 12
        while time.monotonic() < deadline:
            assert child.poll() is None, f"app exited waiting for {label}"
            while GLib.MainContext.default().iteration(False):
                pass
            if check():
                return
            time.sleep(.04)
        raise TimeoutError(label)

    try:
        wait(lambda: bus.name_has_owner(SERVICE), "MPRIS registration")
        daemon = dbus.Interface(bus.get_object("org.freedesktop.DBus", "/org/freedesktop/DBus"),
                                "org.freedesktop.DBus")
        assert daemon.GetConnectionUnixProcessID(SERVICE) == child.pid
        obj = bus.get_object(SERVICE, "/org/mpris/MediaPlayer2")
        root = dbus.Interface(obj, ROOT)
        yield wait, obj, child.stdout
        root.Quit(timeout=4)
        assert child.wait(timeout=10) == 0, child.returncode
    finally:
        if child.poll() is None:
            os.killpg(child.pid, signal.SIGKILL)
            child.wait()
        child.stdout.close()


def transport(app, home, env, bus):
    paths = []
    done = threading.Event()

    class Station(BaseHTTPRequestHandler):
        def do_GET(self):
            paths.append(self.path)
            self.send_response(200)
            self.send_header("Content-Type", "audio/mpeg")
            self.end_headers()
            try:
                self.wfile.write((HERE.parent / "audio/ballpark.mp3").read_bytes())
            except (ConnectionResetError, BrokenPipeError):
                return  # Station switching can close the stream mid-write.
            done.wait(45)

    with ThreadingHTTPServer(("127.0.0.1", 0), Station) as server:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        base = f"http://127.0.0.1:{server.server_port}"
        local = dict(env, A_SPORTS_APP_WEEI_URL=base + "/first", A_SPORTS_APP_WBZ_URL=base + "/second")
        try:
            with launch(app, home, local, bus) as (wait, obj, _):
                props = dbus.Interface(obj, dbus.PROPERTIES_IFACE)
                player = dbus.Interface(obj, PLAYER)

                def get(key):
                    return props.Get(PLAYER, key, timeout=3)

                def status(value):
                    wait(lambda: get("PlaybackStatus") == value, value)

                assert props.Get(ROOT, "Identity") == "A Sports App"
                status("Stopped")
                assert not get("Metadata") and not paths
                # The bus registers before QML and the audio helper are ready.
                def set_volume():
                    props.Set(PLAYER, "Volume", dbus.Double(.24, variant_level=1), timeout=3)
                    return abs(get("Volume") - .24) < .001

                wait(set_volume, "volume")
                dbus.Interface(obj, ROOT).Raise(timeout=3)
                player.Play()
                status("Playing")
                wait(lambda: get("Position") > 0, "audio cursor")
                metadata = get("Metadata")
                assert set(metadata) == {"mpris:trackid", "xesam:title"}
                assert "WEEI" in metadata["xesam:title"]
                player.Pause()
                status("Paused")
                player.PlayPause()
                status("Playing")
                player.Next()
                wait(lambda: "/second" in paths and get("Position") > 0
                     and "Sports Hub" in get("Metadata").get("xesam:title", ""), "next station")
                assert get("Metadata")["mpris:trackid"] != metadata["mpris:trackid"]
                player.Previous()
                wait(lambda: paths.count("/first") == 2 and get("Position") > 0
                     and "WEEI" in get("Metadata").get("xesam:title", ""),
                     "previous station")
                player.Stop()
                status("Stopped")
                assert not get("Metadata")
        finally:
            done.set()
            server.shutdown()
    print("Verified MPRIS transport, station changes, metadata, volume and clean quit.")


def expect(wait, output, message):
    wait(lambda: select.select([output], [], [], 0)[0], message)
    actual = output.readline().strip().decode()
    assert actual == message, (actual, message)


def notifications(app, home, env, bus, profile):
    build_fixture(home)
    local = dict(env, QT_PLUGIN_PATH=str(home / "plugins"))
    service = Notifications(bus)
    owner = bus.request_name(NOTIFY)
    assert owner == dbus.bus.REQUEST_NAME_REPLY_PRIMARY_OWNER
    assert not bus.name_has_owner("org.kde.StatusNotifierWatcher")
    with launch(app, home, local, bus, "-plugin", "sportsfixture") as (wait, _, output):
        wait(lambda: service.receipts, "score notification")
        (sender, title, body, actions), = service.receipts
        assert sender == title == "A Sports App" and "TOR 1 – 3 BOS" in body, service.receipts
        assert len(actions) == 4 and actions[:2] == ["default", "Open"]
        assert actions[2] and actions[3] == "Open game"
        service.ActionInvoked(42, actions[2])

        expect(wait, output, "routed")
        bus.release_name(NOTIFY)
        (home / "daemon-gone").touch()
        expect(wait, output, "fallback")
        assert len(service.receipts) == 1
    print("Verified notification action routing and in-app fallback without daemon or tray.")

    # Cross the lead time on today's slate even if the host is near midnight.
    # Two feeds open a picker. Keep both URLs on loopback even on a regression.
    local.update(TZ="UTC0" if time.gmtime().tm_hour < 23 else "EST5",
                 A_SPORTS_APP_WEEI_URL="http://127.0.0.1:1/weei",
                 A_SPORTS_APP_WBZ_URL="http://127.0.0.1:1/wbz")

    def reminder(action, no_feed=False):
        # Each click consumes its receipt. Start with no dedupe history.
        local["FIXTURE_REMINDER"] = "no-feed" if no_feed else "two-feeds"
        profile.write_text(json.dumps(dict(version=1, settings=dict(
            enabledLeagues=[], alerts=True, reminders=True, favoriteTeams=["nhl:10"],
            teamStations={} if no_feed else {"nhl:10": "weei-fm"}))))
        service.receipts.clear()
        # Some daemons signal a click before replying to Notify.
        service.early_action = action if action == "Record" else None
        with launch(app, home, local, bus, "-plugin", "sportsfixture") as (wait, _, output):
            if action == "fallback":
                expect(wait, output, action)
                assert not service.receipts
                return
            wait(lambda: service.receipts, f"pregame notification for {action}")
            (sender, title, body, actions), = service.receipts
            matchup = "TOR at ANA" if no_feed else "TOR at BOS"
            assert sender == title == "A Sports App" and matchup in body, service.receipts
            labels = ["Open", "Game details", "Game Day"] if no_feed else ["Open", "Listen", "Record", "Game details", "Game Day"]
            assert actions[1::2] == labels, actions
            assert actions[0] == "default" and all(actions[::2]) and len(set(actions[::2])) == len(labels)
            if not service.early_action:
                service.ActionInvoked(42, actions[actions.index(action) - 1])
            expect(wait, output, "Game details" if action == "Open" else action)

    reminder("fallback")
    assert bus.request_name(NOTIFY) == dbus.bus.REQUEST_NAME_REPLY_PRIMARY_OWNER
    for action in ("Listen", "Record", "Game Day", "Game details", "Open"):
        reminder(action)
    reminder("Game details", no_feed=True)
    print("Verified pregame Listen, Record, Game Day, Game details, default click, no-feed and daemon fallback.")


def exercise(app, home):
    profile = home / "config/a-sports-app/live/profile.json"
    profile.parent.mkdir(parents=True)
    profile.write_text(json.dumps(dict(version=1, settings=dict(enabledLeagues=[], alerts=True))))
    env = dict(PATH=os.environ["PATH"], HOME=str(home), XDG_RUNTIME_DIR=str(home),
               XDG_DATA_HOME=str(home / "data"), XDG_CONFIG_HOME=str(home / "config"),
               QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software", LANG="C.UTF-8",
               DBUS_SYSTEM_BUS_ADDRESS=f"unix:path={home}/no-system-bus",
               PULSE_SERVER=f"unix:{home}/no-pulse", ALSA_CONFIG_PATH="/dev/null")
    DBusGMainLoop(set_as_default=True)
    daemon = subprocess.Popen(["dbus-daemon", "--nofork", "--print-address=1",
                               "--config-file=" + str(HERE / "desktop-bus.conf")],
                              env=env, stdout=subprocess.PIPE, text=True)
    try:
        address = daemon.stdout.readline().strip()
        assert address.startswith("unix:")
        env["DBUS_SESSION_BUS_ADDRESS"] = address
        bus = dbus.bus.BusConnection(address)
        transport(app, home, env, bus)
        notifications(app, home, env, bus, profile)
    finally:
        daemon.terminate()
        daemon.wait(timeout=5)


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Run with Python assertions enabled")
    with tempfile.TemporaryDirectory(prefix="sports-desktop-") as tmp:
        exercise(Path(sys.argv[1]).resolve(), Path(tmp))
