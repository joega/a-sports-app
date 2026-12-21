"""Opt-in check of the AirPlay adapter against a disposable Secret Service."""
import json
import os
from pathlib import Path
import secrets
import subprocess
import sys
import tempfile
import time


def exercise(python, root):
    # Never inherit a login bus, keyring socket, display, or home directory.
    env = dict(PATH=os.environ["PATH"], HOME=str(root), XDG_RUNTIME_DIR=str(root),
               XDG_DATA_HOME=str(root / "data"), XDG_CONFIG_HOME=str(root / "config"))
    here = Path(__file__).resolve().parent
    adapter = here.parent / "audio/internal/airplay/storage.py"
    bus = subprocess.Popen(["dbus-daemon", "--nofork", "--print-address=1",
                            "--config-file=" + str(here / "desktop-bus.conf")],
                           env=env, stdout=subprocess.PIPE, text=True)
    try:
        env["DBUS_SESSION_BUS_ADDRESS"] = bus.stdout.readline().strip()
        if not env["DBUS_SESSION_BUS_ADDRESS"].startswith("unix:"):
            raise RuntimeError("Could not isolate the test bus")
        daemon = subprocess.Popen(["gnome-keyring-daemon", "--foreground", "--unlock",
                                   "--components=secrets", "--control-directory", str(root / "control")],
                                  env=env, stdin=subprocess.PIPE, stdout=subprocess.DEVNULL)
        try:
            daemon.stdin.write(secrets.token_hex().encode())
            daemon.stdin.close()
            account = "airplay-" + secrets.token_hex(16)

            def request(op, key=""):
                response = subprocess.run([python, "-I", adapter], env=env, timeout=6,
                                          input=json.dumps([op, account, key]), text=True,
                                          stdout=subprocess.PIPE, check=True)
                return json.loads(response.stdout)

            for _ in range(60):
                if daemon.poll() is not None:
                    raise RuntimeError("Isolated Secret Service exited early")
                if (root / "data/keyrings/login.keyring").is_file():
                    break
                time.sleep(0.05)
            else:
                raise TimeoutError("No isolated login keyring")
            secret = secrets.token_hex(40)
            assert request("load") == ""
            request("save", secret)
            assert request("load") == secret
            request("delete")
            assert request("load") == ""
            request("delete")
            print("Verified AirPlay save, reload and offline deletion in a disposable Linux keyring.")
        finally:
            daemon.terminate()
            daemon.wait(timeout=5)
    finally:
        bus.terminate()
        bus.wait(timeout=5)


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(prefix="sports-vault-") as tmp:
        exercise(Path(sys.argv[1]).absolute(), Path(tmp))
