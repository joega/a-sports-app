#!/usr/bin/env python3
"""Exercise crash recovery with an isolated profile and a paced loopback MP3."""

import argparse
import datetime as dt
import http.server
import json
import queue
import subprocess
import tempfile
import threading
import time
from contextlib import contextmanager
from pathlib import Path


@contextmanager
def stream(mp3):
    stop = threading.Event()
    connections = []

    class Handler(http.server.BaseHTTPRequestHandler):
        def log_message(self, *_):
            pass

        def do_GET(self):
            connections.append(self.path)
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

    with http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server:
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            yield f"http://127.0.0.1:{server.server_port}/radio.mp3", connections
        finally:
            stop.set()
            server.shutdown()
            thread.join()


class Helper:
    def __init__(self, executable, library):
        self.child = subprocess.Popen(
            [executable, "--live", "--null-output", "--library", library],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, encoding="utf-8")
        self.seq = 0
        self.library = {}
        self.messages = queue.Queue()
        self.reader = threading.Thread(target=self.read, daemon=True)
        self.reader.start()

    def read(self):
        for line in self.child.stdout:
            self.messages.put(line)
        self.messages.put(None)

    def wait(self, predicate, timeout=12):
        deadline = time.monotonic() + timeout
        while True:
            try:
                line = self.messages.get(timeout=max(0, deadline - time.monotonic()))
            except queue.Empty:
                raise AssertionError(f"Helper timeout, last library was {self.library}") from None
            if line is None:
                raise AssertionError(f"Helper exited early ({self.child.poll()})")
            reply = json.loads(line)
            self.library = reply.get("library", self.library)
            if not reply["ok"] or reply.get("result", {}).get("error"):
                raise AssertionError(reply)
            if predicate(reply):
                return reply

    def send(self, op, **fields):
        self.seq += 1
        request = dict(v=1, id=self.seq, op=op, **fields)
        print(json.dumps(request), file=self.child.stdin, flush=True)
        return self.wait(lambda reply: reply["id"] == self.seq)

    def dvr(self, action, **fields):
        return self.send("dvr", dvr=dict(action=action, revision=self.library["revision"], **fields))

    def kill(self):
        self.child.kill()
        self.child.wait(timeout=5)


@contextmanager
def helper(executable, library):
    owner = Helper(executable, library)
    try:
        # Desktop startup can block the first QProcess write for several ticks.
        time.sleep(0.35)
        hello = owner.send("hello")
        assert "library" in hello, "initial library must arrive with the handshake"
        yield owner
        if owner.child.poll() is None:
            owner.send("quit")
            if owner.child.wait(timeout=5):
                raise AssertionError("helper did not exit cleanly")
    finally:
        if owner.child.poll() is None:
            owner.kill()
        owner.reader.join(timeout=5)
        owner.child.stdin.close()
        owner.child.stdout.close()


def recording_ready(reply):
    library = reply.get("library", {})
    return (library.get("activeCount") == 1 and
            any(r["status"] == "recording" and r["bytes"] > 3000
                for r in library["recordings"]))


def exercise(executable, folder, url, connections):
    with helper(executable, folder) as first:
        assert first.library["available"], first.library
        # The default reserve can exceed the available space on a CI tmpfs.
        first.dvr("settings", settings=dict(first.library["settings"], freeSpaceReserveBytes=0))
        now = dt.datetime.now(dt.timezone.utc)
        end = now + dt.timedelta(minutes=4)
        first.dvr("schedule", schedule=dict(
            kind="once", date=now.strftime("%Y-%m-%d"), timezone="UTC", enabled=True,
            startTime=now.strftime("%H:%M"), endTime=end.strftime("%H:%M"),
            stationId="custom-recovery", stationName="Loopback", streamUrl=url,
            label="Scheduled recovery"))
        first.wait(recording_ready)
        original, = first.library["recordings"]
        with helper(executable, folder) as second:
            assert not second.library["available"], second.library
            assert "already owns" in second.library["error"], second.library
        first.kill()
        partial = Path(original["folder"]) / original["filename"]
        retained = partial.read_bytes()
        assert retained.startswith(b"OggS") and len(retained) > 3000

    with helper(executable, folder) as resumed:
        resumed.wait(recording_ready)
        rows = resumed.library["recordings"]
        assert len(rows) == 2, rows
        recovered, = [r for r in rows if r["id"] == original["id"]]
        assert recovered["status"] == "partial" and recovered["playable"], recovered
        assert recovered["durationSeconds"] > 0 and not recovered["endedAt"], recovered
        active, = [r for r in rows if r["status"] == "recording"]
        assert active["parentId"] == original["id"], active
        assert active["showId"] == recovered["showId"], active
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
        assert state["activeCount"] == 0 and len(state["recordings"]) == 2, state
        assert all(r["playable"] and r["status"] == "partial" for r in state["recordings"]), state

    index = json.loads((folder / "recordings.json").read_text(encoding="utf-8"))
    assert len(index["seen"]) == 1 and len(index["recordings"]) == 2, index
    assert connections == ["/radio.mp3", "/radio.mp3"], connections
    assert partial.read_bytes() == retained, "Recovery modified the interrupted file"


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("helper", type=Path)
    parser.add_argument("mp3", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as tmp, stream(args.mp3.read_bytes()) as fixture:
        exercise(args.helper.resolve(), Path(tmp).resolve() / "DVR library", *fixture)
    print("Recovered the interrupted part, played both parts and verified one scheduler.")
