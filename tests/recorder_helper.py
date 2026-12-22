"""Private JSON pipe client shared by the offline DVR fixtures."""

import json
import os
import queue
import signal
import socketserver
import subprocess
import threading
import time
from contextlib import contextmanager


class LoopbackServer(socketserver.ThreadingTCPServer):
    """Serve the test station without HTTPServer's reverse DNS lookup."""

    daemon_threads = True

    def __init__(self, handler):
        super().__init__(("127.0.0.1", 0), handler)
        self.server_name, self.server_port = self.server_address


class CommandError(AssertionError):
    def __init__(self, seq, detail):
        # Tests may check a specific error without logging the reply or the URL.
        super().__init__(f"Recorder command {seq} failed")
        self.detail = detail


class Helper:
    def __init__(self, executable, library, strict):
        self.strict = strict
        self.seq = 0
        self.library = {}
        self.crashed = False
        self.messages = queue.Queue(maxsize=128)
        self.stalled = threading.Event()
        # Go's UserCacheDir uses LocalAppData on Windows for the rewind file.
        env = dict(os.environ, XDG_CACHE_HOME=str(library), NO_PROXY="127.0.0.1")
        if os.name == "nt":
            env["LOCALAPPDATA"] = str(library)
        self.child = subprocess.Popen(
            [executable, "--live", "--null-output", "--library", library],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, start_new_session=True,
            env=env)
        self.reader = threading.Thread(target=self.read, daemon=True)
        self.reader.start()

    def read(self):
        # Limit each frame like the desktop client. A stopped consumer must
        # never strand the reader on a full queue during cleanup.
        try:
            while True:
                line = self.child.stdout.readline(32 * 1024 * 1024 + 1)
                self.messages.put(line, timeout=2)
                if not line.endswith(b"\n"):
                    return
        except queue.Full:
            self.stalled.set()

    def next(self, deadline):
        if self.stalled.is_set():
            raise TimeoutError("Recorder reply queue stalled")
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise TimeoutError("Recorder did not reach expected state")
        try:
            line = self.messages.get(timeout=min(5, remaining) if self.strict else remaining)
        except queue.Empty:
            raise TimeoutError("No timely recorder reply") from None
        if not line:
            raise AssertionError(f"Recorder exited early ({self.child.poll()})")
        if not line.endswith(b"\n"):
            raise AssertionError("Incomplete or oversized recorder reply")
        row = json.loads(line)
        if row.get("v") != 1:
            raise AssertionError("Unexpected recorder protocol version")
        self.library = row.get("library", self.library)
        error = row.get("error") or row.get("result", {}).get("error")
        if not row["ok"] or error:
            raise CommandError(self.seq, error or "")
        # Recovery tests deliberately open locked or damaged libraries.
        if self.strict and self.library.get("error"):
            raise AssertionError("Recorder library reported an error")
        return row

    def wait(self, predicate, timeout=12):
        deadline = time.monotonic() + timeout
        while True:
            row = self.next(deadline)
            if predicate(row):
                return row

    def send(self, op, **fields):
        self.seq += 1
        request = dict(v=1, id=self.seq, op=op, **fields)
        try:
            self.child.stdin.write(json.dumps(request).encode() + b"\n")
            self.child.stdin.flush()
        except BrokenPipeError:
            raise AssertionError("Recorder exited before command") from None
        return self.wait(lambda reply: reply["id"] == self.seq)

    def dvr(self, action, **fields):
        return self.send("dvr", dvr=dict(action=action, revision=self.library["revision"], **fields))

    def kill(self):
        self.child.kill()
        if self.child.wait(timeout=5) == 0:
            raise AssertionError("Recorder exited before simulated crash")
        self.crashed = True

    def close(self):
        if self.child.poll() is None:
            self.child.kill()
            self.child.wait(timeout=5)
        leaked = False
        if os.name == "posix":
            try:
                os.killpg(self.child.pid, signal.SIGKILL)
                leaked = True
            except ProcessLookupError:
                pass
        self.reader.join(timeout=5)
        try:
            self.child.stdin.close()
        except BrokenPipeError:
            pass
        if self.reader.is_alive():
            raise AssertionError("Recorder reader did not stop")
        self.child.stdout.close()
        if leaked:
            raise AssertionError("Recorder left a process behind")


@contextmanager
def helper(executable, library, *, strict=False):
    owner = Helper(executable, library, strict)
    try:
        # Desktop startup can block the first QProcess write for several ticks.
        time.sleep(0.35)
        if "library" not in owner.send("hello"):
            raise AssertionError("Initial library missing from handshake")
        yield owner
        if not owner.crashed:
            owner.send("quit")
            if owner.child.wait(timeout=10):
                raise AssertionError("Recorder did not exit cleanly")
    finally:
        owner.close()
