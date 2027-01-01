# SPDX-License-Identifier: MIT
"""TC-SENTRY-026 and TC-SENTRY-028. Only run via run.sh on Linux."""
import contextlib
import hashlib
import http.server
import json
import os
from pathlib import Path
import queue
import re
import socket
import subprocess
import sys
import tempfile
import threading
import time

import sentry_sdk
from sentry_sdk.consts import VERSION
from sentry_sdk.envelope import Envelope

RELAY_SHA256 = "bcbf3e9bb75e555fea3ce3c1aa6873a4485ccccc7b9fa45b482fdb64a374034c"
KEY = "0123456789abcdef" * 2
TRACE = {"trace_id": "1" * 32, "span_id": "2" * 16}
UPSTREAM = 4321
PROXY = 3000
ENV = {k: os.environ[k] for k in ("LD_LIBRARY_PATH", "PATH") if k in os.environ}


def dsn(port):
    return f"http://{KEY}@127.0.0.1:{port}/42"


class Receiver(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_POST(self):
        body = self.rfile.read(int(self.headers["Content-Length"]))
        self.server.events.put((self.path, self.headers, body))
        ack = json.dumps({"id": json.loads(body.split(b"\n", 1)[0])["event_id"]}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(ack)))
        self.end_headers()
        self.wfile.write(ack)


@contextlib.contextmanager
def upstream():
    with http.server.ThreadingHTTPServer(("127.0.0.1", UPSTREAM), Receiver) as server:
        server.events = queue.Queue()
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            yield server.events
        finally:
            server.shutdown()
            thread.join()


@contextlib.contextmanager
def relay(binary):
    with tempfile.TemporaryDirectory() as directory:
        Path(directory, "config.yml").write_text(
            f"relay:\n  mode: proxy\n  host: 127.0.0.1\n  port: {PROXY}\n"
            f"  upstream: http://127.0.0.1:{UPSTREAM}/\nhttp:\n  encoding: identity\n"
        )
        proc = subprocess.Popen([binary, "run", "-c", directory], env=ENV,
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            for _ in range(150):
                assert proc.poll() is None, "Relay exited before accepting connections"
                try:
                    with socket.create_connection(("127.0.0.1", PROXY), timeout=0.2):
                        break
                except OSError:
                    time.sleep(0.05)
            else:
                raise TimeoutError("Relay unavailable")
            yield
        finally:
            proc.terminate()
            try:
                proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait()


def cobol(port, demo=False):
    executable = "build/cobsentry-example" if demo else "build/sentrywire"
    env = dict(ENV, SENTRY_DSN=dsn(port), COBSENTRY_TIMEOUT_MS="5000")
    if not demo:
        env["COBSENTRY_ALLOWED_CODES"] = "IO_ERROR"
    result = subprocess.run([executable], env=env, capture_output=True, timeout=9)
    assert result.returncode == 0 and not result.stderr
    if demo:
        assert not result.stdout
        return None
    assert re.fullmatch(rb"[a-f0-9]{12}4[a-f0-9]{3}[89ab][a-f0-9]{15}\n", result.stdout)
    return result.stdout.strip().decode()


def decode(events, event_id, client, demo=False, forwarded=False):
    path, headers, body = events.get(timeout=10)
    assert path == "/api/42/envelope/"
    assert headers["Content-Type"] == "application/x-sentry-envelope"
    assert headers.get("Content-Encoding") in (None, "identity")
    if not forwarded:
        auth = headers.get_all("X-Sentry-Auth")
        assert len(auth) == 1 and auth[0].startswith("Sentry ")
        fields = [s.strip().split("=", 1) for s in auth[0][7:].split(",")]
        assert len(fields) == 3 and dict(fields) == {
            "sentry_key": KEY, "sentry_version": "7", "sentry_client": client,
        }
        assert KEY.encode() not in body
    envelope = Envelope.deserialize(body)
    assert len(envelope.items) == 1 and envelope.items[0].type == "event"
    event = envelope.get_event()
    assert envelope.headers["event_id"] == event["event_id"]
    assert re.fullmatch("[0-9a-f]{32}", event["event_id"])
    if not demo:
        assert event["event_id"] == event_id
    assert event["level"] == ("error" if demo else "warning")
    assert event["logentry"]["formatted"] == ("COBOL_ERROR" if demo else "IO_ERROR")
    assert event.get("contexts", {}).get("trace", {}) == ({} if demo else TRACE)
    return len(body)


def main():
    if not __debug__ or socket.if_nameindex() != [(1, "lo")]:
        raise RuntimeError("Use the isolated runner with Python assertions enabled")
    binary = Path(sys.argv[1])
    assert hashlib.sha256(binary.read_bytes()).hexdigest() == RELAY_SHA256
    assert VERSION in ("2.78.0", "3.1.0")
    sentry_sdk.init(
        dsn=dsn(UPSTREAM), http_proxy="", https_proxy="", default_integrations=False,
        send_client_reports=False, attach_stacktrace=False, server_name="synthetic",
        release="test@1", environment="test", _experiments={"transport_compression_level": 0},
    )
    with upstream() as events:
        reference = sentry_sdk.capture_event({
            "level": "warning", "logentry": {"formatted": "IO_ERROR"},
            "contexts": {"trace": dict(TRACE)},
        })
        sentry_sdk.flush(timeout=5)
        decode(events, reference, f"sentry.python/{VERSION}")
        client = "cobsentry/1.0.0"
        sizes = [decode(events, cobol(UPSTREAM, demo), client, demo) for demo in (False, True)]
        print(f"TC-SENTRY-028 PASS sentry-sdk {VERSION}, direct COBOL bytes {sizes}")
        with relay(binary):
            sizes = [decode(events, cobol(PROXY, demo), client, demo, forwarded=True)
                     for demo in (False, True)]
        assert events.empty()
        print(f"TC-SENTRY-026 PASS Relay 26.12.2, forwarded bytes {sizes}")


if __name__ == "__main__":
    main()
