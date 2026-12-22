"""Inventory built Qt resource inputs and cross-check artwork source records."""
import argparse
import csv
import hashlib
import json
import sys
import xml.etree.ElementTree as ET
from collections import Counter
from pathlib import Path

root = Path(__file__).resolve().parents[2]


def check(condition, message):
    if not condition:
        raise SystemExit(message)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("build", type=Path, help="CMake build tree after compiling the app")
    build = parser.parse_args().build
    files = {}
    for name in (".qt/rcc/artwork.qrc", ".qt/rcc/sports.qrc", "scores/.qt/rcc/score_data.qrc"):
        for item in ET.parse(build / name).iter("file"):
            alias = item.attrib["alias"]
            check(alias not in files, f"Duplicate resource alias {alias}")
            files[alias] = Path(item.text)

    expected = {}
    for path in (root / "assets").rglob("*"):
        if path.is_file():
            alias = path.relative_to(root)
            if alias.parent.as_posix() in ("assets/teams", "assets/scenes") and alias.suffix == ".png":
                alias = alias.with_suffix("")
            expected[alias.as_posix()] = path.name
    actual = {key for key in files if key.startswith("assets/")}
    check(actual == expected.keys(), f"Resource mismatch: {sorted(actual ^ expected.keys())}")

    with (root / "tools/media-review/team-sources.tsv").open(encoding="utf-8") as source:
        rows = list(csv.DictReader(source, delimiter="\t"))
    teams = {name for key, name in expected.items() if key.startswith("assets/teams/")}
    listed = {row["asset"] for row in rows}
    check(len(listed) == len(rows) and listed <= teams, "Duplicate or missing team image in source table")
    check(all(row["url"] and row["source"] in ("cdn", "cache") for row in rows), "Incomplete team source")
    legacy = {f"{name}.png" for name in "bru buf cel chc det lad ne sd stl tor".split()}
    legacy.update({"bos.svg", "nyy.svg"})
    legacy.update(name for name in teams if name.startswith("nhl-"))
    check(len(legacy) == 42 and teams - listed == legacy, "Review team marks outside the source table")

    catalog = files["audio/stations.json"].read_bytes()
    check(catalog == (root / "audio/stations.json").read_bytes(), "Qt and helper station sources differ")
    stations = json.loads(catalog)
    logos = {name for key, name in expected.items()
             if key.startswith("assets/stations/") and not name.endswith(".md")}
    notes = files["assets/stations/SOURCES.md"].read_text(encoding="utf-8")
    check(len({row["id"] for row in stations}) == len(stations), "Duplicate station ID")
    check({Path(row["artwork"]).name for row in stations} == logos, "Catalog and station logos differ")
    check(all(f"`{name}`" in notes for name in logos), "Missing station source note")

    writer = csv.writer(sys.stdout, delimiter="\t", lineterminator="\n")
    writer.writerow(["input", "sha256"])
    files["audio/ballpark.mp3"] = root / "audio/ballpark.mp3"
    for key, path in sorted(files.items()):
        writer.writerow([key, hashlib.sha256(path.read_bytes()).hexdigest()])
    sources = dict(Counter(row["source"] for row in rows))
    print(f"{len(teams)} team marks ({sources}, {len(legacy)} earlier marks), "
          f"{len(logos)} station marks, {len(stations)} stations, "
          f"{sum(key.startswith('assets/scenes/') for key in files)} scenes", file=sys.stderr)


if __name__ == "__main__":
    main()
