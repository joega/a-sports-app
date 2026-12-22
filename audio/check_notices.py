"""Compare shipped audio notices with the production module graph and native sources."""

import os
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parent
NOTICES = ROOT / "licenses"


def go(*args, **env):
    return subprocess.check_output(
        ["go", *args], cwd=ROOT, encoding="utf-8",
        env={**os.environ, "GOWORK": "off", "CGO_ENABLED": "1", **env},
    ).strip()


def check(name, expected):
    if (NOTICES / name).read_text(encoding="utf-8") != expected:
        raise SystemExit(f"Notice differs from upstream in {name}")


def modules():
    check("sys.txt", (Path(go("env", "GOROOT")) / "LICENSE").read_text(encoding="utf-8"))
    inventory = {
        tuple(line.split()) for line in (NOTICES / "audio.txt").read_text(encoding="utf-8").splitlines()
        if re.match(r"^\S+ v[0-9]", line)
    }
    template = "{{with .Module}}{{if not .Main}}{{.Path}} {{.Version}} {{.Dir}}{{end}}{{end}}"
    for target in ("linux/amd64", "windows/amd64", "darwin/amd64", "darwin/arm64"):
        system, arch = target.split("/")
        listing = go("list", "-mod=readonly", "-deps", "-f", template, ".",
                     GOOS=system, GOARCH=arch)
        found = set()
        for entry in sorted(set(listing.splitlines())):
            module, version, directory = entry.split(" ", 2)
            name = module.split("/")[-1] + ".txt"
            found.add((module, version, name))
            source = Path(directory)
            license_text = (source / "LICENSE").read_text(encoding="utf-8")
            if module == "github.com/braheezy/shine-mp3":
                license_text = license_text.replace("\f", "")
            check(name, license_text)
            if module == "github.com/gen2brain/malgo":
                header = (source / "miniaudio.h").read_text(encoding="utf-8")
                check("miniaudio.txt", header.rsplit("/*\n", 1)[1].split("*/")[0])
        if found != inventory:
            raise SystemExit(f"Review module changes for {target} {found ^ inventory}")
        print(f"Checked {target}")


def codec_notices(source):
    # Group identical terms across architectures while retaining source credits.
    groups = {}
    for path in sorted(source.rglob("*")):
        relative = path.relative_to(source)
        if relative.parts[0] not in ("celt", "silk", "src", "include", "dnn"):
            continue
        if path.suffix not in (".c", ".h") or "tests" in relative.parts:
            continue
        content = path.read_text(encoding="utf-8")
        credits = []
        for block in re.findall(r"/\*(.*?)\*/", content, re.S):
            block = "\n".join(line.strip().strip("*").strip() for line in block.splitlines()).strip()
            credit, marker, terms = block.partition("Redistribution and use")
            if re.search(r"Copyright.*\d{4}", credit, re.I):
                credits.append(credit.strip())
            if marker and credits:
                terms = marker + terms
                key = " ".join(terms.split())
                groups.setdefault(key, (terms, {}))[1]["\n".join(credits)] = None
                credits = []
            elif "Berlin, 28.11.1994" in block:
                groups[block] = (block, {})
    sections = []
    for terms, credits in groups.values():
        sections.append("\n\n".join([*credits, terms]))
    return "\n\n".join(sections) + "\n"


def native(build):
    for name in ("opus", "opusenc"):
        source = build / "native" / name / "src" / f"sports_{name}"
        check(name + ".txt", (source / "COPYING").read_text(encoding="utf-8"))
        check(name + "-credits.txt", codec_notices(source))


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: python3 audio/check_notices.py BUILD_DIRECTORY")
    modules()
    native(Path(sys.argv[1]))
