#!/usr/bin/env python3
"""Run the installed login recorder against a loopback station and fake systemctl."""

import argparse
import datetime as dt
import filecmp
import json
import os
import shlex
import shutil
import socketserver
import subprocess
import sys
import tempfile
import threading
import time
from contextlib import contextmanager
from pathlib import Path

sys.dont_write_bytecode = True
from recorder_helper import CommandError, helper
from recorder_recovery import recording_ready, stream


# Keep the service a direct child of this test so even a failed assertion
# leaves no detached recorder behind. The shim only forwards argv.
SHIM = """
import json, os, socket, sys
with socket.socket(socket.AF_UNIX) as conn:
    conn.settimeout(8)
    conn.connect(os.path.join(os.environ["XDG_RUNTIME_DIR"], "control"))
    conn.sendall(json.dumps(sys.argv[1:]).encode() + b"\\n")
    sys.exit(0 if conn.recv(1) == b"1" else 1)
"""


class Units:
    def __init__(self, library):
        self.library = library
        self.unit = None
        self.service = None
        self.starts = 0
        self.stopped = False
        self.legacy = False
        self.reject = None

    def run(self, args):
        assert args[:2] == ["--user", "--no-ask-password"], args
        action, *options = args[2:]
        if action == self.reject:
            self.reject = None
            return False
        if action == "enable":
            self.unit = Path(options[-1])
            assert self.unit.parent == self.library / "login-recorder", self.unit
            if options == [str(self.unit)]:
                return
            assert options == ["--now", str(self.unit)], args
        elif action == "stop":
            assert options == [self.unit.name], args
            # Stop while systemd still has the link to the unit file.
            assert self.service.wait(timeout=3) == 0
            self.stopped = True
            return
        elif action == "disable":
            if self.legacy and options == ["--now", self.unit.name]:
                assert self.service.wait(timeout=3) == 0
            else:
                assert self.stopped and options == [self.unit.name], args
            self.stopped = False
            self.unit = None
            return
        else:
            assert options == [self.unit.name], args
            if action == "reset-failed":
                return
            assert action == "start", args
        assert self.service is None or self.service.poll() is not None
        text = self.unit.read_text()
        assert "WantedBy=default.target" in text and "Restart=on-failure" in text
        command, = [line.removeprefix("ExecStart=:") for line in text.splitlines()
                    if line.startswith("ExecStart=:")]
        argv = shlex.split(command.replace("%%", "%"))
        assert argv == [str(self.unit.parent / "a-sports-audio"),
                        "--recorder", "--library", str(self.library)], argv
        self.service = subprocess.Popen(argv, stdin=subprocess.DEVNULL)
        self.starts += 1


@contextmanager
def mock_systemd(root, library):
    units = Units(library)

    class Control(socketserver.StreamRequestHandler):
        def handle(self):
            self.connection.settimeout(5)
            result = units.run(json.loads(self.rfile.readline()))
            self.wfile.write(b"0" if result is False else b"1")

    shim = root / "systemctl"
    shim.write_text(f"#!{sys.executable}\n" + SHIM)
    shim.chmod(0o700)
    for name, script in {
        "notify-send": 'printf "%s\\n" "$*" >> "$HOME/notices"\n',
        "systemd-inhibit": 'touch_lock="$HOME/sleep-lock"\n'
                           'echo "$*" > "$touch_lock"\n'
                           '/usr/bin/cat\n'
                           'echo released >> "$touch_lock"\n',
    }.items():
        tool = root / name
        tool.write_text("#!/bin/sh\n" + script)
        tool.chmod(0o700)
    # This script runs as its own test process. Never fall through to host
    # tools, the desktop session bus or real user configuration.
    os.environ.update(PATH=str(root), HOME=str(root), XDG_RUNTIME_DIR=str(root),
                      XDG_CONFIG_HOME=str(root), DBUS_SESSION_BUS_ADDRESS="disabled:")
    with socketserver.UnixStreamServer(str(root / "control"), Control) as control:
        thread = threading.Thread(target=control.serve_forever, daemon=True)
        thread.start()
        try:
            yield units
        finally:
            control.shutdown()
            thread.join()
            if units.service is not None and units.service.poll() is None:
                units.service.kill()
                units.service.wait(timeout=5)


def wait_for(predicate, timeout=6):
    deadline = time.monotonic() + timeout
    while not predicate():
        if time.monotonic() >= deadline:
            raise AssertionError("Recorder did not reach expected state")
        time.sleep(0.1)


def exercise(executable, library, units, url, connections, after_quit, previous):
    notices = library.parent / "notices"
    lock = library.parent / "sleep-lock"
    installed = library / "login-recorder/a-sports-audio"
    # A harmless trailing ELF payload gives the ordinary offline test two
    # distinct running helpers. Package checks also exercise a real release.
    original_helper = previous
    if not previous or filecmp.cmp(previous, executable, shallow=False):
        original_helper = library.parent / "older-helper"
        shutil.copyfile(executable, original_helper)
        with original_helper.open("ab") as out:
            out.write(b"test build")
        original_helper.chmod(0o700)
    with helper(original_helper, library) as first:
        assert first.library["available"] and not first.library.get("loginEnabled")
        assert units.unit is None
        first.dvr("settings", settings=dict(first.library["settings"], freeSpaceReserveBytes=0))
        # Failed registration keeps local ownership. Failed startup after
        # handoff retains the opt-in and never falls back to a second owner.
        for action, managed in (("enable", False), ("start", True)):
            units.reject = action
            try:
                first.dvr("enableLogin")
            except CommandError as error:
                assert f"Cannot {action}" in error.detail, error
            else:
                raise AssertionError("unexpected login success")
            assert first.library["loginEnabled"] == managed
            assert first.library["available"] != managed
        units.reject = None
        first.dvr("retryLogin")
        assert first.library["loginEnabled"] and first.library["available"]
        units.legacy = bool(previous)
        first.dvr("disableLogin")
        units.legacy = False
        assert first.library["available"] and not first.library["loginEnabled"]
        first.dvr("enableLogin")
        assert first.library["loginEnabled"] and first.library["available"]
        first.dvr("metadataBackup")
        first.dvr("recorderOptions", options=dict(
            sleepProtection=True, notifyStarts=True, notifyOutcomes=True))
        assert first.library["sleepProtection"] == "standby"
        now = dt.datetime.now(dt.timezone.utc)
        if previous:
            # A real enabled rule must survive the change of owner, but
            # must never be due while the test is running.
            future = now + dt.timedelta(hours=6)
            first.dvr("schedule", schedule=dict(
                kind="weekly", weekdays=[1, 2, 3, 4, 5], timezone="UTC", enabled=True,
                startTime=future.strftime("%H:%M"),
                endTime=(future + dt.timedelta(minutes=15)).strftime("%H:%M"),
                stationId="custom-login", stationName="Loopback", streamUrl=url,
                label="Weekday trial"))
            weekly, = first.library["schedules"]
            assert weekly["nextStart"] and filecmp.cmp(original_helper, installed, shallow=False)
        if after_quit:
            now = (now + dt.timedelta(seconds=6, minutes=1)).replace(second=0, microsecond=0)
        end = now + dt.timedelta(minutes=4)
        first.dvr("schedule", schedule=dict(
            kind="once", date=now.strftime("%Y-%m-%d"), timezone="UTC", enabled=True,
            startTime=now.strftime("%H:%M"), endTime=end.strftime("%H:%M"),
            stationId="custom-login", stationName="Loopback", streamUrl=url,
            label="Login test"))
        if not after_quit:
            first.wait(recording_ready)
            original, = first.library["recordings"]

    assert units.service.poll() is None
    if after_quit:
        assert not connections and not lock.exists() and not notices.exists()
        assert dt.datetime.now(dt.timezone.utc) < now
        wait_for(lambda: connections, 75)
    wait_for(lambda: notices.exists() and "Recording started" in notices.read_text())
    wait_for(lambda: lock.exists() and "--what=sleep" in lock.read_text())
    assert "released" not in lock.read_text()
    with helper(executable, library) as second:
        assert second.library["loginEnabled"] and second.library["activeCount"] == 1
        if not recording_ready({"library": second.library}):
            second.wait(recording_ready)
        assert second.library["sleepProtection"] == "active"
        active, = second.library["recordings"]
        if not after_quit:
            assert active["id"] == original["id"]
        try:
            second.dvr("disableLogin")
        except CommandError as error:
            assert "still active" in error.detail, error
        else:
            raise AssertionError("active owner allowed disable")
        assert second.library["loginUpdateAvailable"]
        try:
            second.dvr("updateLogin")
        except CommandError as error:
            assert "still active" in error.detail, error
        else:
            raise AssertionError("active owner allowed update")
        assert units.service.poll() is None
        second.dvr("retryLogin")
        assert units.starts == 2
        if previous:
            assert filecmp.cmp(original_helper, installed, shallow=False)
            assert weekly in second.library["schedules"]
        second.dvr("stopRecord", id=active["id"])
        second.wait(lambda reply: reply.get("library", {}).get("activeCount") == 0)
        wait_for(lambda: "released" in lock.read_text())
        wait_for(lambda: len(notices.read_text().splitlines()) >= 2)
        messages = notices.read_text()
        assert len(messages.splitlines()) == 2 and "Partial recording saved" in messages
        assert all(private not in messages for private in ("Loopback", "Login test", url))
        assert connections == ["/radio.mp3"]
        unit = units.unit
        units.reject = "start"
        try:
            second.dvr("updateLogin")
        except CommandError as error:
            assert "previous recorder is running again" in error.detail, error
        else:
            raise AssertionError("unexpected update success")
        assert units.starts == 3 and filecmp.cmp(original_helper, installed, shallow=False)
        assert second.library["loginUpdateAvailable"] and second.library["available"]
        second.dvr("updateLogin")
        assert not second.library.get("loginUpdateAvailable")
        assert units.unit == unit and second.library["loginEnabled"]
        assert units.starts == 4 and filecmp.cmp(executable, installed, shallow=False)
        assert second.library["sleepProtection"] == "standby"
        second.dvr("updateLogin")
        assert units.starts == 4 and not list(installed.parent.glob(".helper-*"))
        if previous:
            assert weekly in second.library["schedules"]
    if previous:
        with helper(previous, library, strict=True) as old:
            assert old.library["loginEnabled"] and weekly in old.library["schedules"]
            saved, = old.library["recordings"]
            assert saved["id"] == active["id"] and saved["playable"]

    # Fail between sessions. The marker must prevent a silent local takeover.
    units.service.kill()
    units.service.wait(timeout=5)
    with helper(executable, library) as third:
        assert third.library["loginEnabled"] and not third.library["available"]
        assert third.library["error"]
        third.dvr("retryLogin")
        assert third.library["available"] and third.library["loginEnabled"]
        assert units.starts == 5
        third.dvr("disableLogin")
        assert third.library["available"] and not third.library.get("loginEnabled")
        assert units.unit is None
    with helper(executable, library) as local:
        assert local.library["available"] and not local.library.get("loginEnabled")
        row, = local.library["recordings"]
        assert row["id"] == active["id"] and row["playable"]
        if previous:
            assert weekly in local.library["schedules"]
        assert notices.read_text() == messages
        assert connections == ["/radio.mp3"]


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("helper", type=Path)
    parser.add_argument("mp3", type=Path)
    parser.add_argument("--previous-helper", type=Path, help="start a capture with an earlier installed recorder")
    parser.add_argument("--after-quit", action="store_true",
                        help="Wait for a real minute boundary with no client running")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as tmp, stream(args.mp3.read_bytes()) as fixture:
        root = Path(tmp).resolve()
        library = root / "DVR 100% $test"
        with mock_systemd(root, library) as units:
            exercise(args.helper.resolve(), library, units, *fixture, args.after_quit,
                     args.previous_helper.resolve() if args.previous_helper else None)
    print("Verified opt-in, one capture across clients, retry after failure and idle disable.")
