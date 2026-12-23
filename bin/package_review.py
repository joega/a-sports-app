"""Review the extracted candidate, then save the archive and its inventory together."""

import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
RUNTIME = ROOT / "tools/runtime-review"
LICENSES = Path("share/licenses/a-sports-app")


def checksum(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def check_notices(prefix, mac=False, appimage=False):
    notices = prefix / ("a-sports-app.app/Contents/Resources/licenses" if mac else LICENSES)
    required = [ROOT / name for name in (
        "LICENSE", "assets/README.md", "scores/Sportray-LICENSE.txt",
        "share/licenses/GPL-3.0-only.txt", "share/licenses/LGPL-3.0-only.txt")]
    required.extend((ROOT / "audio/licenses").glob("*.txt"))
    if (prefix / "lib/libicuuc.so.73.2").is_file():
        required.append(ROOT / "share/licenses/icu-73.2.txt")
    if appimage:
        runtime_notices = list(RUNTIME.glob("*.txt"))
        expected = {"AppImage", "libfuse", "squashfuse", "zlib", "zstd", "musl", "mimalloc"}
        missing = expected - {source.stem for source in runtime_notices}
        if missing:
            raise SystemExit("Missing launcher notice sources: " + ", ".join(sorted(missing)))
        required.extend(runtime_notices)
    for source in required:
        packaged = notices / source.name
        if packaged.is_symlink() or not packaged.is_file() or packaged.read_bytes() != source.read_bytes():
            raise SystemExit(f"Missing or modified notice: {packaged}")

    qt = (notices / "Qt.txt").read_text(encoding="utf-8")
    versions = re.match(r"A Sports App (\d+\.\d+\.\d+) uses Qt (\d+\.\d+\.\d+)\n", qt)
    if not versions:
        raise SystemExit("Missing application or Qt version in Qt.txt")
    app_version, qt_version = versions.groups()
    template = (ROOT / "share/Qt.txt.in").read_text(encoding="utf-8")
    if qt != template.replace("@PROJECT_VERSION@", app_version).replace("@Qt6_VERSION@", qt_version):
        raise SystemExit("Modified Qt notice")
    return app_version, qt_version


def audio_info(helper):
    # Read the final binary, without exposing build flags or local compiler paths.
    output = subprocess.check_output(["go", "version", "-m", helper], encoding="utf-8")
    modules = {}
    for line in output.splitlines()[1:]:
        columns = line.strip().split("\t")
        if columns[0] == "=>":
            raise SystemExit("Review locally replaced Go modules before packaging")
        if columns[0] == "dep":
            modules[columns[1]] = columns[2]
    text = (ROOT / "audio/licenses/audio.txt").read_text(encoding="utf-8")
    reviewed = dict(re.findall(r"^(\S+) (v\S+)\s+\S+\.txt$", text, re.M))
    if not reviewed or modules != reviewed:
        raise SystemExit(f"Review audio module versions against audio.txt: {modules}")
    return {"toolchain": output.splitlines()[0].rsplit(": ", 1)[-1], "modules": modules}


def inventory(tree):
    """Record actual contents, including the layout of Mac framework symlinks."""
    # macOS may create temporary directories through the /var symlink.
    tree = tree.resolve(strict=True)
    records = {}
    for path in sorted(tree.rglob("*")):
        name = path.relative_to(tree).as_posix()
        if path.is_symlink():
            target = os.readlink(path)
            if os.path.isabs(target) or tree not in path.resolve(strict=True).parents:
                raise SystemExit(f"Nonportable link in package: {name}")
            records[name] = {"link": target}
        elif path.is_file():
            records[name] = {"sha256": checksum(path), "bytes": path.stat().st_size}
    return records


def save_candidate(archive, prefix, output):
    """Called only after the package and smoke checks pass."""
    appimage = archive.suffix == ".AppImage"
    mac = sys.platform == "darwin"
    version, qt = check_notices(prefix, mac, appimage)
    folder = "a-sports-app.app/Contents/MacOS" if mac else "bin"
    helper = prefix / folder / ("a-sports-audio.exe" if os.name == "nt" else "a-sports-audio")
    digest = checksum(archive)
    report = {
        "format": 1, "distribution": "private-test", "archive": archive.name,
        "sha256": digest, "version": version, "qt": qt, "audio": audio_info(helper),
        "files": inventory(prefix.parent if appimage else prefix),
    }
    output.mkdir(parents=True)
    shutil.copy(archive, output / archive.name)
    (output / (archive.name + ".sha256")).write_bytes(f"{digest}  {archive.name}\n".encode("ascii"))
    (output / (archive.name + ".inventory.json")).write_bytes(
        (json.dumps(report, indent=2, sort_keys=True) + "\n").encode("utf-8"))
    print(f"Verified {output / archive.name} ({len(report['files'])} inventory entries)")
