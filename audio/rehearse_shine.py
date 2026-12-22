"""Privately rebuild the helper against a marked copy of its Shine dependency."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

SOURCE = Path(__file__).resolve().parent
SHINE = "github.com/braheezy/shine-mp3"
MARKER = "A Sports App private Shine relink check"


def smoke(binary):
    commands = "".join(
        json.dumps({"v": 1, "id": i, "op": op}) + "\n"
        for i, op in enumerate(("hello", "play", "quit"), 1)
    )
    output = subprocess.check_output([binary, "--null-output"], input=commands,
                                     encoding="utf-8", timeout=20)
    replies = {r["id"]: r for r in map(json.loads, output.splitlines()) if r["id"]}
    if (list(replies) != [1, 2, 3] or not all(r["ok"] for r in replies.values())
            or replies[1]["durationMs"] < 60000 or not replies[2]["playing"]):
        raise SystemExit("Offline demo playback failed")
    print("Verified silent playback of embedded demo", replies[1]["durationMs"], "ms")


def rehearse(build, scratch):
    if scratch == SOURCE or SOURCE in scratch.parents:
        raise SystemExit("Choose a scratch directory outside the audio source tree")
    opus = build / "native" / "opus"
    for name in ("libopus.a", "libopusenc.a"):
        if not (opus / "lib" / name).is_file():
            raise SystemExit(f"Build the pinned native codecs first, missing {name}")
    scratch.mkdir(parents=True, exist_ok=False)
    helper = scratch / "audio"
    shutil.copytree(SOURCE, helper, ignore=shutil.ignore_patterns("__pycache__", "a-sports-audio*"))
    env = {
        **os.environ, "GOPROXY": "off", "GONOPROXY": "none", "GOWORK": "off", "GOTOOLCHAIN": "local",
        "GOENV": "off", "GOFLAGS": "", "CGO_ENABLED": "1",
        "GOCACHE": str(scratch / "cache"), "GOTMPDIR": str(scratch), "TMPDIR": str(scratch),
        "CGO_CFLAGS": f'-O2 -g "-I{opus / "include" / "opus"}"',
        "CGO_LDFLAGS": f'"-L{opus / "lib"}"',
    }

    def go(*args):
        return subprocess.check_output(["go", *args], cwd=helper, env=env,
                                       stderr=subprocess.STDOUT, encoding="utf-8")

    # Stage the complete cached module, including the original LICENSE.
    directory = go("list", "-mod=readonly", "-m", "-f", "{{.Dir}}", SHINE).strip()
    if not directory:
        raise SystemExit("Shine is missing from the Go module cache")
    shine = scratch / "shine-mp3"
    shutil.copytree(directory, shine)
    layer = shine / "pkg" / "mp3" / "layer3.go"
    constructor = "func NewEncoder(sampleRate, channels int) *Encoder {"
    original = layer.read_text(encoding="utf-8")
    if original.count(constructor) != 1:
        raise SystemExit("Review the new Shine constructor before relinking")
    layer.chmod(0o644)
    layer.write_text(original.replace(constructor, constructor + f'\n\tprintln("{MARKER}")'),
                     encoding="utf-8")
    go("mod", "edit", f"-replace={SHINE}=../shine-mp3")
    binary = scratch / "a-sports-audio"
    go("build", "-mod=readonly", "-trimpath", "-buildvcs=false", "-o", str(binary), ".")
    metadata = go("version", "-m", str(binary))
    if "=>\t../shine-mp3" not in metadata or MARKER.encode() not in binary.read_bytes():
        raise SystemExit("Missing local Shine replacement or marker in helper")
    print(metadata)
    smoke(binary)
    result = go("test", "-mod=readonly", "-trimpath", "-count=1", "-v", "-run",
                "^TestSonosStream(WriteError)?$", ".")
    print(result)
    if result.count(MARKER) != 2:
        raise SystemExit("Expected both tests to reach the marked encoder")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("Usage: python3 audio/rehearse_shine.py BUILD_DIRECTORY NEW_SCRATCH_DIRECTORY")
    try:
        rehearse(Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve())
    except subprocess.CalledProcessError as error:
        raise SystemExit(error.output) from error
