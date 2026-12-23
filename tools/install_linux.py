#!/usr/bin/env python3
"""Stage a trusted A Sports App AppImage and switch its per-user launcher."""

import argparse
import fcntl
import json
import os
from pathlib import Path
import re
import shlex
import subprocess
import sys
from tempfile import TemporaryDirectory

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "bin"))
from package_review import checksum, inventory


def verify(tree, report):
    required = ["AppRun", "a-sports-app.png", "usr/bin/a-sports-app",
                "usr/bin/a-sports-audio", "a-sports-app.desktop"]
    if not all((tree / name).is_file() for name in required):
        raise SystemExit("Incomplete A Sports App installation")
    if not all(os.access(tree / name, os.X_OK) for name in ("AppRun", "usr/bin/a-sports-app", "usr/bin/a-sports-audio")):
        raise SystemExit("Missing permissions on A Sports App executables")
    if inventory(tree) != report["files"]:
        raise SystemExit("Installed files differ from the verified package inventory")


def stage(root, image):
    image = image.resolve(strict=True)
    report = json.loads(image.with_name(image.name + ".inventory.json").read_bytes())
    digest = checksum(image)
    if (image.suffix != ".AppImage" or report.get("format") != 1
            or report.get("archive") != image.name or report.get("sha256") != digest):
        raise SystemExit("AppImage does not match its inventory")
    dest = root / digest
    if dest.is_symlink():
        raise SystemExit("Unexpected version link")
    if not dest.exists():
        with TemporaryDirectory(dir=root) as work:
            subprocess.run([image, "--appimage-extract"], cwd=work,
                           stdout=subprocess.DEVNULL, check=True)
            tree = Path(work) / "squashfs-root"
            verify(tree, report)
            tree.rename(dest)
    else:
        verify(dest, report)
    metadata = root / (digest + ".json")
    with TemporaryDirectory(dir=root) as work:
        new = Path(work) / "inventory"
        new.write_text(json.dumps(report), encoding="utf-8")
        new.replace(metadata)
    return dest


def version(link):
    if not link.is_symlink():
        if link.exists():
            raise SystemExit(f"Will not replace {link}")
        return None
    name = os.readlink(link)
    if not re.fullmatch("[0-9a-f]{64}", name):
        raise SystemExit(f"Unrecognized version link at {link}")
    dest = link.parent / name
    if dest.is_symlink() or not (dest / "AppRun").is_file():
        raise SystemExit(f"Missing installation at {dest}")
    return dest


def point(link, dest):
    with TemporaryDirectory(dir=link.parent) as tmp:
        new = Path(tmp) / "link"
        new.symlink_to(dest.name)
        new.replace(link)


def install(home, image=None):
    root = home / ".local/opt/a-sports-app"
    current, previous = root / "current", root / "previous"
    launcher = home / ".local/bin/a-sports-app"
    desktop = Path(os.environ.get("XDG_DATA_HOME") or home / ".local/share") / "applications/a-sports-app.desktop"
    if not desktop.is_absolute() or any(c in str(home) for c in "\n\r"):
        raise SystemExit("Unsupported installation path")
    root.mkdir(mode=0o700, parents=True, exist_ok=True)
    with (root / ".install.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        old, fallback = version(current), version(previous)
        if image is None and fallback is None:
            raise SystemExit("No previous installation")
        if image:
            target = stage(root, image)
        else:
            target = fallback
            report = json.loads((root / (target.name + ".json")).read_bytes())
            if report.get("sha256") != target.name:
                raise SystemExit("Unrecognized rollback inventory")
            verify(target, report)
        # AppRun uses its own directory for Qt, the helper and profile restarts.
        script = '#!/bin/sh\nexec ' + shlex.quote(str(current / "AppRun")) + ' "$@"\n'
        # The desktop entry parser consumes escapes before parsing Exec.
        command = re.sub(r'(["`$\\])', r'\\\1', str(launcher)).replace("%", "%%").replace("\\", "\\\\")
        icon = str(current / "a-sports-app.png").replace("\\", "\\\\")
        entry = (target / "a-sports-app.desktop").read_text(encoding="utf-8")
        if "Exec=a-sports-app --mode live" not in entry.splitlines() or "Icon=a-sports-app" not in entry.splitlines():
            raise SystemExit("Unexpected desktop entry")
        # This entry launches whichever version is active, even after a rollback.
        entry = re.sub(r"(?m)^X-AppVersion=.*\n?", "", entry)
        entry = entry.replace("Exec=a-sports-app --mode live", f'Exec="{command}" --mode live')
        entry = entry.replace("Icon=a-sports-app\n", f"Icon={icon}\n")
        files = [(launcher, script, 0o755), (desktop, entry, 0o644)]
        for path, text, _ in files:
            if path.is_symlink() or (path.exists() and path.read_bytes() != text.encode()):
                raise SystemExit(f"Will not replace another launcher at {path}")
        for path, text, mode in files:
            if not path.exists():
                path.parent.mkdir(parents=True, exist_ok=True)
                with TemporaryDirectory(dir=path.parent) as tmp:
                    new = Path(tmp) / path.name
                    new.write_bytes(text.encode())
                    new.chmod(mode)
                    os.link(new, path)
        if target != old:
            if old:
                point(previous, old)
            point(current, target)
        print(f"Active installation: {target}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--install", type=Path, help="trusted AppImage with adjacent inventory")
    action.add_argument("--rollback", action="store_true", help="switch to the previous installation")
    install(Path.home(), parser.parse_args().install)
