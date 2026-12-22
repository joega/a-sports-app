"""Rehearse an extracted private Linux audio kit from empty caches."""

import os
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parent


def rebuild(work):
    work.mkdir(parents=True, exist_ok=False)
    env = {
        **os.environ, "GOWORK": "off", "GOENV": "off", "GOFLAGS": "",
        "GOTOOLCHAIN": "local", "GOMODCACHE": str(work / "modules"),
        "GOCACHE": str(work / "cache"), "TMPDIR": str(work),
        "GOTMPDIR": str(work), "GOPROXY": (ROOT / "proxy").as_uri(),
        "GONOPROXY": "none", "GOSUMDB": "off", "CGO_ENABLED": "1",
    }

    def run(*args):
        subprocess.run(args, cwd=ROOT / "audio", env=env, check=True)

    sums = (ROOT / "audio" / "go.sum").read_bytes()
    run("go", "mod", "download")
    if sums != (ROOT / "audio" / "go.sum").read_bytes():
        raise SystemExit("Go needed checksums absent from the packaged go.sum")
    env["GOPROXY"] = "off"
    run("go", "mod", "verify")
    run("cmake", "-S", ROOT, "-B", work)
    run("cmake", "--build", work, "--target", "sports_opusenc")
    run(sys.executable, "check_notices.py", work)
    run(sys.executable, "rehearse_shine.py", work, work / "relinked")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: python3 rebuild.py NEW_BUILD_DIRECTORY")
    rebuild(Path(sys.argv[1]).resolve())
