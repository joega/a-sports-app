#!/usr/bin/env python3
"""Exercise crash recovery with an isolated profile and a paced loopback MP3."""

import argparse
import datetime as dt
import http.server
import json
import os
import subprocess
import sys
import tempfile
import threading
import time
from contextlib import contextmanager
from pathlib import Path

sys.dont_write_bytecode = True
from recorder_helper import LoopbackServer, helper


@contextmanager
def stream(mp3):
    stop = threading.Event()
    connections = []

    class Handler(http.server.BaseHTTPRequestHandler):
        def log_message(self, *_):
            pass

        def do_GET(self):
            connections.append(self.path)
            self.connection.settimeout(3)
            self.send_response(200)
            self.send_header("Content-Type", "audio/mpeg")
            self.end_headers()
            try:
                # The bundled fixture is constant-rate MPEG audio at 80 kb/s.
                for offset in range(0, len(mp3), 1000):
                    self.wfile.write(mp3[offset:offset + 1000])
                    if stop.wait(0.1):
                        return
            except OSError:
                pass  # Killing or stopping the recorder closes the stream.

    with LoopbackServer(Handler) as server:
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            yield f"http://127.0.0.1:{server.server_port}/radio.mp3", connections
        finally:
            stop.set()
            server.shutdown()
            thread.join()


def recording_ready(reply):
    library = reply.get("library", {})
    return (library.get("activeCount") == 1 and
            any(r["status"] == "recording" and r["bytes"] > 3000
                for r in library["recordings"]))


@contextmanager
def restarted_capture(executable, folder, url):
    with helper(executable, folder) as first:
        assert first.library["available"]
        # The default reserve can exceed the available space on a CI tmpfs.
        first.dvr("settings", settings=dict(first.library["settings"], freeSpaceReserveBytes=0))
        now = dt.datetime.now(dt.timezone.utc)
        end = now + dt.timedelta(minutes=4)
        first.dvr("schedule", schedule=dict(
            kind="once", date=now.strftime("%Y-%m-%d"), timezone="UTC", enabled=True,
            startTime=now.strftime("%H:%M"), endTime=end.strftime("%H:%M"),
            stationId="custom-recovery", stationName="Loopback", streamUrl=url,
            preRollSeconds=30, postRollSeconds=60, label="Boston postgame"))
        first.wait(recording_ready)
        original, = first.library["recordings"]
        with helper(executable, folder) as second:
            assert not second.library["available"]
            assert "already owns" in second.library["error"]
        first.kill()
        partial = Path(original["folder"]) / original["filename"]
        retained = partial.read_bytes()
        assert retained.startswith(b"OggS") and len(retained) > 3000

    with helper(executable, folder) as resumed:
        resumed.wait(recording_ready)
        rows = resumed.library["recordings"]
        assert len(rows) == 2
        recovered, = [r for r in rows if r["id"] == original["id"]]
        assert recovered["status"] == "partial" and recovered["playable"]
        assert recovered["durationSeconds"] > 0 and not recovered["endedAt"]
        active, = [r for r in rows if r["status"] == "recording"]
        assert active["parentId"] == original["id"]
        assert active["showId"] == recovered["showId"]
        yield resumed, recovered, active, partial, retained


def exercise(executable, folder, url, connections):
    """Build two playable parts for migration, including with older helpers."""
    with restarted_capture(executable, folder, url) as (resumed, recovered, active, partial, retained):
        resumed.dvr("stopRecord", id=active["id"])
        resumed.wait(lambda reply: reply.get("library", {}).get("activeCount") == 0)

    with helper(executable, folder) as reopened:
        # Play both parts through the real saved decoder. Give the restarted
        # scheduler a full poll interval to notice an unconsumed occurrence.
        poll_after = time.monotonic() + 1.25
        for row in (recovered, active):
            reopened.dvr("playSaved", kind="recording", id=row["id"], positionMs=0)
            reopened.wait(lambda r: r.get("savedId") == row["id"] and r["positionMs"] > 100)
            reopened.send("stop")
        time.sleep(max(0, poll_after - time.monotonic()))
        reopened.dvr("refresh")
        state = reopened.library
        assert state["activeCount"] == 0 and len(state["recordings"]) == 2
        assert all(r["playable"] and r["status"] == "partial" for r in state["recordings"])

    index = json.loads((folder / "recordings.json").read_text(encoding="utf-8"))
    assert len(index["seen"]) == 1 and len(index["recordings"]) == 2
    assert connections == ["/radio.mp3", "/radio.mp3"]
    assert partial.read_bytes() == retained, "Recovery modified the interrupted file"


def exercise_show(executable, folder, url, connections, ui):
    with restarted_capture(executable, folder, url) as (resumed, original, active, partial, retained):
        resumed.kill()

    # A second crash leaves a middle file we can make unavailable later.
    with helper(executable, folder) as third:
        # The Qt client resumes near one second and must render and click
        # Pause before EOF, even on a busy software renderer. Count playable
        # 48 kHz frames instead of sleeping from the first file write.
        third.wait(lambda reply: recording_ready(reply) and any(
            r["status"] == "recording" and r.get("growingFrames", 0) >= 6 * 48000
            for r in reply["library"]["recordings"]), timeout=20)
        rows = sorted(third.library["recordings"], key=lambda r: r["showPart"])
        first, middle, last = rows
        assert first["id"] == original["id"] and middle["id"] == active["id"]
        assert last["parentId"] == middle["id"] and last["status"] == "recording"
        assert len({r["showId"] for r in rows}) == 1
        for field in ("plannedStart", "plannedEnd", "captureStart", "captureEnd"):
            assert len({r[field] for r in rows}) == 1
        assert first["plannedStart"] != first["captureStart"]
        assert first["plannedEnd"] != first["captureEnd"]
        third.dvr("stopRecord", id=last["id"])
        third.wait(lambda reply: reply.get("library", {}).get("activeCount") == 0)

    with helper(executable, folder) as listener:
        assert all(r["playable"] and r["status"] == "partial"
                   and r["showResumeState"] == "play" for r in listener.library["recordings"])
        listener.dvr("playSaved", kind="recording", id=middle["id"])
        listener.wait(lambda r: r.get("savedId") == middle["id"] and r["positionMs"] > 100)
        listener.send("pause")
        listener.dvr("bookmark", id=middle["id"], title="Halftime")

    def target(session, expected, state):
        rows = session.library["recordings"]
        assert len(rows) == 3 and session.library["activeCount"] == 0
        assert all(r["showResumeId"] == expected["id"] and r["showResumeState"] == state for r in rows)
        return rows[0].get("showResumePosition", 0)

    with helper(executable, folder) as reopened:
        assert target(reopened, middle, "resume") > 0
    path = Path(middle["folder"]) / middle["filename"]
    path.rename(folder.parent / "held-out.opus")
    with helper(executable, folder) as missing:
        assert target(missing, last, "resume") == 0
        row, = [r for r in missing.library["recordings"] if r["id"] == middle["id"]]
        assert row["status"] == "missing" and row["bookmarks"][0]["name"] == "Halftime"
        missing.dvr("playSaved", kind="recording", id=last["id"], positionMs=0)
        missing.wait(lambda r: r.get("savedId") == last["id"] and r["positionMs"] >= 1000)
        missing.send("pause")

    if ui:
        # Open the same disposable library in the real Qt client. The helper
        # retains exclusive ownership, so the previous client must exit first.
        subprocess.run([ui, "recoveredShow"], check=True, timeout=45,
                       env=dict(os.environ, SPORTS_RECOVERY_FIXTURE=str(folder),
                                SPORTS_TEST_HELPER=str(executable), QT_QPA_PLATFORM="offscreen",
                                QT_QUICK_BACKEND="software"))
    with helper(executable, folder) as player:
        if not ui:
            position = target(player, last, "resume")
            assert position >= 1
            player.dvr("playSaved", kind="recording", id=last["id"], positionMs=round(position*1000))
            player.wait(lambda r: r.get("savedId") == last["id"] and r["state"] == "paused"
                        and r["positionMs"] == r["durationMs"])
            player.dvr("refresh")
        assert target(player, first, "replay") == 0
        player.dvr("playSaved", kind="recording", id=first["id"], positionMs=0)
        player.wait(lambda r: r.get("savedId") == first["id"] and r["positionMs"] > 100)
        player.wait(lambda r: r.get("savedId") == last["id"] and r["positionMs"] > 100)
        player.send("stop")

    index = json.loads((folder / "recordings.json").read_text(encoding="utf-8"))
    assert len(index["seen"]) == 1 and len(index["recordings"]) == 3
    assert connections == ["/radio.mp3"] * 3
    assert partial.read_bytes() == retained, "Recovery modified the interrupted file"


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("helper", type=Path)
    parser.add_argument("mp3", type=Path)
    parser.add_argument("--ui", type=Path, help="optional live_audio_tests executable")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as tmp, stream(args.mp3.read_bytes()) as fixture:
        exercise_show(args.helper.resolve(), Path(tmp).resolve() / "DVR library", *fixture, args.ui)
    print("Recovered two crashes, skipped a missing middle part, resumed and replayed one show.")
