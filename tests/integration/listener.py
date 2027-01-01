# SPDX-License-Identifier: MIT
"""Capture exact paths, headers and octets on a loopback-only temporary receiver."""
from contextlib import contextmanager
from http.server import BaseHTTPRequestHandler, HTTPServer
import threading
import time

from host import PREFIX


@contextmanager
def listener(status=200, headers=None, *, interim=False, delay=0, tls=None):
    seen = []

    class Capture(BaseHTTPRequestHandler):
        def handle(self):
            try:
                super().handle()
            except (BrokenPipeError, ConnectionResetError):
                if not tls:
                    raise

        def log_message(self, *args):
            pass

        def do_POST(self):
            seen.append((self.path, self.headers,
                         self.rfile.read(int(self.headers['Content-Length']))))
            if delay:
                time.sleep(delay)
            if not status:
                return
            try:
                if interim:
                    self.wfile.write(b'HTTP/1.1 103 Early Hints\r\n'
                                     b'X-Sentry-Rate-Limits: 99::project\r\n\r\n')
                self.send_response(status)
                for name, value in (headers or {}).items():
                    for field in value if isinstance(value, list) else [value]:
                        self.send_header(name, field)
                self.end_headers()
                self.wfile.write(b'untrusted-diagnostic')
            except (BrokenPipeError, ConnectionResetError):
                pass

    with HTTPServer(('127.0.0.1', 0), Capture) as server:
        if tls:
            server.socket = tls.wrap_socket(server.socket, server_side=True)
        thread = threading.Thread(target=server.serve_forever, args=(0.005,), daemon=True)
        thread.start()
        try:
            dsn = PREFIX + f':{server.server_port}/42'
            yield dsn.replace('http:', 'https:') if tls else dsn, seen
        finally:
            server.shutdown()
            thread.join()
