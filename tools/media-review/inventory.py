"""Inventory built Qt resource inputs and cross-check artwork source records."""
import argparse
import csv
import hashlib
import json
import re
import sys
import xml.etree.ElementTree as ET
from collections import Counter
from pathlib import Path

root = Path(__file__).resolve().parents[2]


def check(condition, message):
    if not condition:
        raise SystemExit(message)


def station_sources(stations, logos, notes):
    """Match each catalog entry to its station page and local artwork credit."""
    check(len({row["id"] for row in stations}) == len(stations), "Duplicate station ID")
    check({row["artwork"] for row in stations} == {"assets/" + name for name in logos},
          "Catalog and station artwork differ")

    # Matching the page as well as the filename catches exchanged logos
    # and requires a separate credit for each ESPN New York frequency.
    credits = {}
    sources = {}
    for line in notes.splitlines():
        if not line.startswith("| `"):
            continue
        filename, page, source = (cell.strip() for cell in line.strip("|").split("|"))
        name = filename.strip("`")
        link = re.fullmatch(r"\[.+?\]\((https://\S+)\)", page)
        check(link, f"Missing station page for {name}")
        key = (name, link[1])
        check(key not in credits, f"Duplicate credit for {key}")
        if source == "Original station tile":
            check(name.endswith(".svg") and name not in sources, f"Invalid original tile: {name}")
            credits[key] = "original"
            sources[name] = ""
            continue
        if name == "espn-new-york.png" and source.startswith("Same ESPN New York wordmark"):
            credits[key] = "shared"
            continue
        image = re.fullmatch(r"\[.+?\]\((https://\S+)\)", source)
        check(image and name not in sources, f"Missing or conflicting artwork source for {name}")
        credits[key] = "broadcaster"
        sources[name] = image[1]

    # The original Sports Hub entry predates the tables.
    intro = notes.split("##", 1)[0]
    image = re.search(r"^https://985thesportshub\.com/\S+", intro, re.MULTILINE)
    check("`sports-hub.png`" in intro and image, "Missing Sports Hub artwork source")
    credits["sports-hub.png", "https://985thesportshub.com/"] = "broadcaster"
    sources["sports-hub.png"] = image[0]

    receiver = notes.partition("## Shared radio icon")[2]
    check("`radio.svg` is an original" in receiver, "Missing original receiver credit")
    pages = re.findall(r"\[([^]]+)\]\((https://[^)]+)\)", receiver)
    result = []
    for station in sorted(stations, key=lambda row: row["id"]):
        name = Path(station["artwork"]).name
        station_id = station["id"]
        if name == "radio.svg":
            # Player links in the notes can differ from catalog home pages.
            call = station_id.split("-")[0].upper()
            matches = [(label, url) for label, url in pages if call in label.split()]
            check(len(matches) == 1, f"Missing or ambiguous receiver credit for {station_id}")
            pages.remove(matches[0])
            result.append((station_id, name, "original", matches[0][1], ""))
        else:
            page = station["websiteUrl"]
            kind = credits.pop((name, page), None)
            check(kind and name in sources, f"Check station source for {station_id}: {name}, {page}")
            if kind == "original":
                check(name == station_id + ".svg", f"Wrong station tile for {station_id}")
            result.append((station_id, name, kind, page, sources[name]))
    check(not credits and not pages, f"Unused station credits: {list(credits)} {pages}")
    return result


def station_report():
    folder = root / "assets/stations"
    stations = json.loads((root / "audio/stations.json").read_bytes())
    logos = {path.name for path in folder.iterdir() if path.suffix != ".md"}
    records = station_sources(stations, logos, (folder / "SOURCES.md").read_text(encoding="utf-8"))
    writer = csv.writer(sys.stdout, delimiter="\t", lineterminator="\n")
    writer.writerow(["station", "asset", "kind", "page", "source", "sha256"])
    for record in records:
        writer.writerow([*record, hashlib.sha256((folder / record[1]).read_bytes()).hexdigest()])
    print(f"{len(records)} stations, {len(logos)} files, {dict(Counter(r[2] for r in records))}", file=sys.stderr)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    inputs = parser.add_mutually_exclusive_group(required=True)
    inputs.add_argument("build", nargs="?", type=Path, help="CMake build tree after compiling the app")
    inputs.add_argument("--stations-only", action="store_true", help="Audit station sources without a build")
    args = parser.parse_args()
    if args.stations_only:
        return station_report()
    build = args.build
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
    records = station_sources(stations, logos, notes)
    for name in logos | {"SOURCES.md"}:
        alias = "assets/stations/" + name
        check(files[alias].read_bytes() == (root / alias).read_bytes(), f"Station input differs: {name}")

    writer = csv.writer(sys.stdout, delimiter="\t", lineterminator="\n")
    writer.writerow(["input", "sha256"])
    files["audio/ballpark.mp3"] = root / "audio/ballpark.mp3"
    for key, path in sorted(files.items()):
        writer.writerow([key, hashlib.sha256(path.read_bytes()).hexdigest()])
    sources = dict(Counter(row["source"] for row in rows))
    print(f"{len(teams)} team marks ({sources}, {len(legacy)} earlier marks), "
          f"{len(logos)} station artwork files, {len(records)} stations, "
          f"{sum(key.startswith('assets/scenes/') for key in files)} scenes", file=sys.stderr)


if __name__ == "__main__":
    main()
