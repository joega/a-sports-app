#!/usr/bin/env python3
"""Opt-in Linux field check with a real station and a temporary user service.

No profile, persistent service, playback device or notification settings are
used. The service is bounded even if the runner disappears. Normal exit
removes the library including the captured audio.
"""

import argparse
import datetime as dt
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import uuid
from contextlib import contextmanager

sys.dont_write_bytecode = True
from recorder_helper import helper

ROOT = Path(__file__).resolve().parents[1]


def require(ok, message):
    if not ok:
        raise RuntimeError(message)


@contextmanager
def recorder(executable, folder):
    # Match the production owner's safety settings without installing or
    # enabling a login unit. Only the disposable library opts in.
    marker = folder / "login-recorder.enabled"
    marker.touch(mode=0o600, exist_ok=False)
    marker.write_text("1\n")
    unit = f"a-sports-trial-{uuid.uuid4().hex}.service"
    subprocess.run(["systemd-run", "--user", "--collect", "--quiet", "--unit", unit,
                    "--property=RuntimeMaxSec=200", "--property=UMask=0077",
                    "--property=NoNewPrivileges=yes", "--property=TimeoutStopSec=20",
                    "--service-type=exec", str(executable), "--recorder", "--library",
                    str(folder)], check=True, timeout=15)
    try:
        yield
    finally:
        # A failed startup can already have been collected. Preserve the
        # original exception in that case.
        subprocess.run(["systemctl", "--user", "stop", unit], check=sys.exc_info()[0] is None, timeout=30)


def exercise(executable, folder, station):
    with helper(executable, folder) as app:
        require(app.library["available"] and app.library["loginEnabled"], "No recorder connection")
        # Leave enough time for the scheduling client to exit before capture.
        # Round up to the next whole minute with at least 20s of lead time.
        earliest = dt.datetime.now(dt.timezone.utc) + dt.timedelta(seconds=20)
        start = earliest.replace(second=0, microsecond=0) + dt.timedelta(minutes=1)
        end = start + dt.timedelta(minutes=1)
        padded = start - dt.timedelta(seconds=10)
        finish = end + dt.timedelta(seconds=5)
        app.dvr("schedule", schedule=dict(
            kind="weekly", weekdays=[start.isoweekday() % 7], timezone="UTC", enabled=True,
            startTime=start.strftime("%H:%M"), endTime=end.strftime("%H:%M"),
            stationId=station["id"], stationName=station["name"], label="Temporary field check",
            preRollSeconds=10, postRollSeconds=5))
        schedule, = app.library["schedules"]
        require(dt.datetime.fromisoformat(schedule["nextStart"]) == start, "Incorrect first window")
    delay = padded.timestamp() - time.time()
    require(0 < delay <= 71, "Did not exit before capture")
    print(f'{station["id"]} scheduled. Client closed {delay:.1f}s before start. Waiting for automatic finish.', flush=True)
    time.sleep(finish.timestamp() - time.time() + 3)
    with helper(executable, folder) as app:
        require(app.library["loginEnabled"] and app.library["available"], "Lost the recorder")
        require(not app.library["activeCount"], "Capture missed the stop boundary")
        row, = app.library["recordings"]
        schedule, = app.library["schedules"]
        require(dt.datetime.fromisoformat(schedule["nextStart"]) == start + dt.timedelta(days=7),
                "Wrong next weekly airing")
        require(row["stationId"] == station["id"] and row["scheduleId"] == schedule["id"],
                "Unexpected recording")
        for field, instant in (("plannedStart", start), ("plannedEnd", end),
                               ("captureStart", padded), ("captureEnd", finish)):
            require(dt.datetime.fromisoformat(row[field]) == instant, "Wrong recording window")
        print(f'Status {row["status"]}, {row["durationSeconds"]:.3f}s, {row["bytes"]} bytes', flush=True)
        # A slow station connection can consume some pre-roll. Never accept
        # a partial recording for a different reason or a late program start.
        require(row["playable"] and (row["status"] == "complete" or
                (row["status"] == "partial" and row["reason"] == "started after capture window began")),
                "Capture failed or ended early")
        require(65 <= row["durationSeconds"] <= 85, "Unexpected amount of recorded audio")
        require((Path(row["folder"]) / row["filename"]).stat().st_size == row["bytes"], "Byte count changed")
        for field, instant in (("startedAt", padded), ("endedAt", finish)):
            delta = (dt.datetime.fromisoformat(row[field]) - instant).total_seconds()
            print(f"{field} offset {delta:+.3f}s")
            require(abs(delta) < (10 if field == "startedAt" else 5), "Capture boundary drifted")
        app.dvr("playSaved", kind="recording", id=row["id"])
        app.wait(lambda r: r.get("savedId") == row["id"] and r["positionMs"] >= 1500)
        app.send("pause")
    with helper(executable, folder) as app:
        saved, = app.library["recordings"]
        require(saved["id"] == row["id"] and saved["resumePosition"] >= 1.5, "Progress lost")
        app.dvr("playSaved", kind="recording", id=saved["id"])
        first = app.wait(lambda r: r.get("savedId") == saved["id"] and r["playing"])
        require(first["positionMs"] >= 1499, "Did not resume")
        app.send("seek", positionMs=int(saved["durationSeconds"] * 1000) - 1000)
        app.wait(lambda r: r.get("savedId") == saved["id"] and r["state"] == "paused"
                 and r["positionMs"] == r["durationMs"])
        print("Next week scheduled once, resumed saved audio and reached the end.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    stations = {s["id"]: s for s in json.loads((ROOT / "audio/stations.json").read_text())}
    parser.add_argument("helper", type=Path)
    parser.add_argument("--station", required=True, choices=sorted(stations))
    args = parser.parse_args()
    binary = args.helper.resolve(strict=True)
    with tempfile.TemporaryDirectory(prefix="sports-trial-") as tmp:
        library = Path(tmp).resolve()
        with recorder(binary, library):
            exercise(binary, library, stations[args.station])
    print("PASS  Temporary user service stopped and library removed.")
