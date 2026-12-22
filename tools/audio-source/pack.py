"""Assemble a deterministic private helper source ZIP from a committed revision."""

import hashlib
import io
import json
from pathlib import Path
import re
import subprocess
import sys
import tarfile
import zipfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]


def output(*command):
    return subprocess.check_output(command, cwd=ROOT)


def pack(build, destination):
    revision = output("git", "rev-parse", "HEAD").decode().strip()
    snapshot = output("git", "archive", revision, "audio", "LICENSE",
                      "cmake/Opus.cmake", "cmake/OpusEncoder.cmake")
    with tarfile.open(fileobj=io.BytesIO(snapshot)) as archive:
        files = {item.name: archive.extractfile(item).read()
                 for item in archive if item.isfile()}
    files["REVISION"] = (revision + "\n").encode()
    for name in ("CMakeLists.txt", "rebuild.py", "README.md"):
        files[name] = (HERE / name).read_bytes()

    cache = (build / "CMakeCache.txt").read_text(encoding="utf-8")
    pins = files["cmake/Opus.cmake"].decode()
    for name in ("opus", "opusenc"):
        key = f"SPORTS_{name.upper()}_ARCHIVE"
        path = re.search(rf"^{key}:STRING=(.+)$", cache, re.M)[1]
        archive = Path(path)
        if path.startswith("https://"):
            archive = build / "native" / name / "src" / archive.name
        if not archive.is_file():
            raise SystemExit(f"Supply the cached {name} source archive at {archive}")
        data = archive.read_bytes()
        digest = re.search(rf'URL "\$\{{{key}\}}"\s+URL_HASH SHA256=([0-9a-f]+)', pins)[1]
        if hashlib.sha256(data).hexdigest() != digest:
            raise SystemExit(f"Source hash mismatch for {name}")
        files[name + ".tar.gz"] = data

    proxy = Path(output("go", "env", "GOMODCACHE").decode().strip()) / "cache/download"
    module = json.loads(subprocess.check_output(
        ["go", "mod", "edit", "-json", "/dev/stdin"], input=files["audio/go.mod"], cwd=ROOT))
    if module.get("Replace"):
        raise SystemExit("Review module replacements before assembling sources")
    sums = {tuple(line.split()[:2]) for line in files["audio/go.sum"].decode().splitlines()}
    # Older modules need transitive manifests even for a pruned production build.
    for path, pin in sums:
        if pin.endswith("/go.mod"):
            name = f"{path}/@v/{pin.removesuffix('/go.mod')}.mod"
            files["proxy/" + name] = (proxy / name).read_bytes()
    for dep in module["Require"]:
        path, version = dep["Path"], dep["Version"]
        if not {(path, version), (path, version + "/go.mod")} <= sums:
            raise SystemExit(f"Missing checksums for {path}")
        for suffix in ("info", "mod", "zip"):
            name = f"{path}/@v/{version}.{suffix}"
            files["proxy/" + name] = (proxy / name).read_bytes()

    with zipfile.ZipFile(destination, mode="x") as kit:
        for name, data in sorted(files.items()):
            kit.writestr(zipfile.ZipInfo("audio-source/" + name), data)
    print(revision, hashlib.sha256(destination.read_bytes()).hexdigest(), destination)


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("Usage: python3 tools/audio-source/pack.py CMAKE_BUILD NEW_ZIP")
    pack(Path(sys.argv[1]), Path(sys.argv[2]))
