#!/usr/bin/env python3
"""Switch between two trusted Linux AppImages in a disposable home."""

import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile


ROOT = Path(__file__).resolve().parents[1]
INSTALL = ROOT / "tools/install_linux.py"


def check(previous, candidate, work):
    home = work / "Montréal trial"
    home.mkdir(mode=0o700)
    env = dict(PATH="/usr/bin:/bin", HOME=str(home), LANG="C.UTF-8",
               QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software",
               DBUS_SESSION_BUS_ADDRESS="disabled:", TMPDIR=str(work))
    for name in ("CONFIG_HOME", "DATA_HOME", "STATE_HOME", "CACHE_HOME", "RUNTIME_DIR"):
        folder = home / name.lower()
        folder.mkdir(mode=0o700)
        env["XDG_" + name] = str(folder)
    selection = home / ".local/opt/a-sports-app"
    launcher = home / ".local/bin/a-sports-app"
    files = {
        home / "config_home/a-sports-app/live/profile.json": b'{"version":1,"settings":{"volume":0.3}}',
        home / "config_home/a-sports-app/live/scoreboard.json": b'{"grid":true,"pins":["nhl:123","mlb:123"]}',
        home / "data_home/a-sports-app/dvr/keep.opus": b"recording sentinel",
    }
    for path, data in files.items():
        path.parent.mkdir(parents=True, mode=0o700, exist_ok=True)
        path.write_bytes(data)

    def run(*args):
        return subprocess.check_output(args, cwd=work, env=env, timeout=120, text=True).strip()

    def switch(image, fallback=None, rollback=False):
        args = ["--rollback"] if rollback else ["--install", image]
        run(sys.executable, INSTALL, *args)
        report = json.loads(Path(str(image) + ".inventory.json").read_bytes())
        current = selection / "current"
        if os.readlink(current) != report["sha256"]:
            raise RuntimeError("Launcher selected the wrong package")
        if fallback and os.readlink(selection / "previous") != fallback:
            raise RuntimeError("Lost the previous package")
        actual = run(launcher, "--version")
        info = current / "usr/share/a-sports-app/build.txt"
        expected = info.read_text().strip() if info.is_file() else "a-sports-app " + report["version"]
        if actual != expected or any(path.read_bytes() != data for path, data in files.items()):
            raise RuntimeError("Unexpected launcher identity or modified trial data")
        run(launcher, "--mode", "sample", "--null-output", "--audio-smoke-test")
        print("Rollback" if rollback else "Install", actual)
        return report["sha256"]

    old = switch(previous)
    new = switch(candidate, old)
    switch(previous, new, rollback=True)
    switch(candidate, old)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("previous", type=Path)
    parser.add_argument("candidate", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as folder:
        check(args.previous.resolve(strict=True), args.candidate.resolve(strict=True), Path(folder).resolve())
