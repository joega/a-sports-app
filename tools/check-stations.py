"""Opt-in check of the bundled catalog using the built audio helper, without playback."""

import argparse
from collections import Counter
import json
import os
from pathlib import Path
import subprocess
import time


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("helper", type=Path)
    parser.add_argument("stations", nargs="*", help="Bundled IDs only. Defaults to the entire catalog.")
    args = parser.parse_args()
    catalog = Path(__file__).resolve().parents[1] / "audio" / "stations.json"
    ids = [row["id"] for row in json.loads(catalog.read_text(encoding="utf-8"))]
    if set(args.stations) - set(ids):
        parser.error("Unknown bundled station")
    env = os.environ.copy()
    for name in ("A_SPORTS_APP_WEEI_URL", "A_SPORTS_APP_WBZ_URL"):
        env.pop(name, None)
    results = Counter()
    for station in dict.fromkeys(args.stations or ids):
        if results:
            time.sleep(0.5)
        result = subprocess.run([args.helper.resolve(), "--check-station"], env=env,
                                input=json.dumps({"stationId": station}).encode(),
                                stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=11, check=True)
        reply = json.loads(result.stdout)
        status = reply.get("status")
        if reply.get("stationId") != station or status not in (
                "ok", "timeout", "unavailable", "unsupported", "restricted", "invalid"):
            raise SystemExit("Unexpected station check response")
        print(station, status, flush=True)
        results[status] += 1
    print(dict(results))
    return int(bool(set(results) - {"ok"}))


if __name__ == "__main__":
    raise SystemExit(main())
