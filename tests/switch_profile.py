"""Launch the actual live executable twice on an isolated Linux desktop bus."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time


def test(app, gdbus, home):
    env = dict(os.environ, HOME=str(home), QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software",
               XDG_DATA_HOME=str(home / "data"), XDG_CONFIG_HOME=str(home / "config"),
               XDG_STATE_HOME=str(home / "state"), XDG_CACHE_HOME=str(home / "cache"))
    data = home / "data/a-sports-app"
    original = home / "config/a-sports-app/live"
    original.mkdir(parents=True)
    prefs = original / "profile.json"
    prefs.write_text(json.dumps(dict(version=1, settings=dict(enabledLeagues=[], alerts=False))))
    source = home / "data/Sportray Desktop Prototype/profile.json"
    source.parent.mkdir(parents=True)
    source.write_text(json.dumps(dict(schemaVersion=1, favoriteTeamIds=["mlb:2"], alertsEnabled=True,
                                      enabledLeagues=[], liveMode=True, tickerEnabled=False)))
    before = source.read_bytes()

    def migrate(action, *args, fail=False):
        result = subprocess.run([app, "--migration", action, *args], capture_output=True,
                                env=env, timeout=15)
        assert bool(result.returncode) == fail, (action, result.stderr)
        return json.loads(result.stderr if fail else result.stdout)

    def launch(profile, dvr):
        child = subprocess.Popen([app, "--mode", "live", "--view", "library", "--null-output"], env=env)
        bus = [gdbus, "call", "--session", "--dest", "org.freedesktop.DBus",
               "--object-path", "/org/freedesktop/DBus", "--method",
               "org.freedesktop.DBus.GetConnectionUnixProcessID", "org.mpris.MediaPlayer2.ASportsApp"]
        try:
            until = time.monotonic()+12
            while time.monotonic() < until:
                assert child.poll() is None
                owner = subprocess.run(bus, env=env, capture_output=True, timeout=3)
                if (owner.returncode == 0 and owner.stdout.strip() == f"(uint32 {child.pid},)".encode()
                        and (dvr / "recordings.lock").exists() and (profile / "profile.json.lock").exists()):
                    break
                time.sleep(.1)
            else:
                raise AssertionError("live window did not acquire expected profile, recorder and bus")
            if profile != original:
                assert not (data / "dvr/recordings.json").exists()
                migrate("rollback", "--token", token, fail=True)
            subprocess.run([gdbus, "call", "--session", "--dest", "org.mpris.MediaPlayer2.ASportsApp",
                            "--object-path", "/org/mpris/MediaPlayer2", "--method",
                            "org.mpris.MediaPlayer2.Quit"], check=True, env=env, timeout=5)
            assert child.wait(timeout=10) == 0
            assert not (profile / "profile.json.lock").exists()
        finally:
            if child.poll() is None:
                child.kill()
                child.wait()

    token = migrate("preview")["token"]
    migrate("stage", "--token", token)
    migrate("activate", "--token", token)
    copy = data / "imports" / token
    launch(copy / "profile", copy / "dvr")
    assert json.loads((copy / "profile/profile.json").read_bytes())["settings"]["favoriteTeams"] == ["mlb:2"]
    retained = (copy / "dvr/recordings.json").read_bytes()
    migrate("rollback", "--token", token)
    launch(original, data / "dvr")
    assert retained == (copy / "dvr/recordings.json").read_bytes()
    assert source.read_bytes() == before
    print("Verified imported and original live launches with separate DVR owners.")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(prefix="profile switch ") as root:
        test(Path(sys.argv[1]).resolve(), sys.argv[2], Path(root))
