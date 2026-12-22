"""Collect attribution leads for the Linux Qt 6.12.1 SDK from its SPDX 2.x records."""

import argparse
from collections import defaultdict
import hashlib
import json
from pathlib import Path


def review(prefix, sdk):
    packages = {}
    owners = defaultdict(set)
    dependencies = defaultdict(set)
    deployed = set()
    entries = {}
    for source in sorted((sdk / "sbom").glob("*-6.12.1.spdx.json")):
        data = json.loads(source.read_text(encoding="utf-8"))
        packages.update((p["SPDXID"], p) for p in data["packages"])
        for item in data["files"]:
            entries[Path(item["fileName"])] = (source.name, item)
        for edge in data["relationships"]:
            start, end = edge["spdxElementId"], edge["relatedSpdxElement"]
            if edge["relationshipType"] == "CONTAINS":
                owners[end].add(start)
            elif edge["relationshipType"] == "DEPENDS_ON":
                dependencies[start].add(end)

    results = defaultdict(list)
    for directory in ("lib", "plugins", "qml"):
        if not (prefix / directory).is_dir():
            raise SystemExit(f"Missing {directory} in {prefix}")
        for path in sorted((prefix / directory).rglob("*")):
            if path.is_symlink() or not path.is_file():
                continue
            name = path.relative_to(prefix)
            content = path.read_bytes()
            if not content or content != (sdk / name).read_bytes():
                raise SystemExit(f"SDK mismatch for {name}")
            if name.name == "qmldir" or name.name in {
                "libicudata.so.73.2", "libicui18n.so.73.2", "libicuuc.so.73.2"
            }:
                results["SDK files outside Qt SPDX binary records"].append(name)
                continue
            if name not in entries:
                raise SystemExit(f"Unmapped file {name}")
            source, item = entries[name]
            # Match Qt's SPDX identifier. This does not authenticate the SDK.
            digest = hashlib.sha1(content).hexdigest()
            if not any(c["algorithm"] == "SHA1" and c["checksumValue"] == digest
                       for c in item["checksums"]):
                raise SystemExit(f"SPDX checksum mismatch for {name}")
            if "LGPL-3.0-only" not in item["licenseConcluded"].split(" OR "):
                raise SystemExit(f"Review Qt license options for {name}")
            owner = owners[item["SPDXID"]]
            if not owner:
                raise SystemExit(f"No SPDX package for {name}")
            deployed.update(owner)
            results[source].append(name)

    # Follow bundled code only. Other deployed Qt modules have their own file
    # records. Imported system libraries and build tools have separate terms.
    bundled = set()
    pending = list(deployed)
    while pending:
        for target in dependencies[pending.pop()]:
            is_source = "-qt-3rdparty-sources-" in target
            is_library = "-qt-bundled-3rdparty-" in target
            if (is_source or is_library) and target not in bundled:
                bundled.add(target)
                pending.append(target)
    if not bundled:
        raise SystemExit("No bundled Qt attribution records found")
    print("Qt 6.12.1 Linux x86-64 runtime inventory")
    print("Copyright (C) The Qt Company Ltd. and other contributors.")
    print("The Qt binary records below include the LGPL-3.0-only option.")
    print("Bundled components retain separate terms. These SDK records are")
    print("review evidence and do not include all required license texts.")
    for source, files in sorted(results.items()):
        print(f"\n{source} ({len(files)})")
        for name in files:
            print(f"  {name}")
    print(f"\nBundled third-party records ({len(bundled)})")
    for key in sorted(bundled):
        item = packages[key]
        print(f"\n{item['name']} {item.get('versionInfo', '')}".rstrip())
        print(item["licenseConcluded"])
        print(item["copyrightText"])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("prefix", type=Path, help="extracted AppImage usr directory")
    parser.add_argument("sdk", type=Path, help="Qt 6.12.1 gcc_64 directory")
    args = parser.parse_args()
    review(args.prefix, args.sdk)
