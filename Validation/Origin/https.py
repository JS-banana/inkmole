"""Optional loopback TLS control for the synthetic WebKit page."""

import ssl
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    timeout = 5

    def log_message(self, *args):
        pass

    def handle(self):
        try:
            super().handle()
        except OSError:
            pass  # A cancelled fetch can disconnect between the two events.

    def send_error(self, code, message=None, explain=None):
        self.send_response_only(code)
        self.send_header("Connection", "close")
        self.end_headers()

    def parse_request(self):
        if not super().parse_request():
            return False
        lengths = self.headers.get_all("Content-Length", ["0"])
        if (
            len(self.raw_requestline) + len(self.headers.as_bytes()) > 16 * 1024
            or "Transfer-Encoding" in self.headers
            or len(lengths) != 1
            or not lengths[0].isdecimal()
            or len(lengths[0]) > 5
        ):
            self.send_error(400)
            return False
        self.size = int(lengths[0])
        return True

    def respond(self, mime, first, last=b""):
        self.send_response_only(200)
        self.send_header("Content-Type", mime + "; charset=utf-8")
        self.send_header("Content-Length", str(len(first) + len(last)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("Connection", "close")
        self.end_headers()
        self.wfile.write(first)
        self.wfile.flush()
        if last:
            time.sleep(0.2)
            self.wfile.write(last)
            self.wfile.flush()

    def do_GET(self):
        if self.path.partition("?")[0] != "/" or self.size:
            return self.send_error(400)
        self.respond("text/html", html)

    def do_POST(self):
        if self.path != "/chat" or not 0 < self.size <= 64 * 1024:
            return self.send_error(400)
        body = self.rfile.read(self.size)
        if len(body) != self.size:
            return self.send_error(400)
        try:
            text = body.decode("utf-8")
        except UnicodeDecodeError:
            return self.send_error(400)
        data = text.replace("\r\n", "\n").replace("\r", "\n").replace("\n", "\ndata: ")
        last = "event: answer\ndata: 这是来自 HTTPS 的独立回复。\n\ndata: [DONE]\n\n"
        self.respond("text/event-stream", f"data: {data}\n\n".encode(), last.encode())


_, page, certificate, key = sys.argv
html = Path(page).read_bytes()
tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
tls.load_cert_chain(certificate, key)
with ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server:
    server.socket = tls.wrap_socket(server.socket, server_side=True, do_handshake_on_connect=False)
    print(server.server_port, flush=True)
    server.serve_forever()
