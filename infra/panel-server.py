#!/usr/bin/env python3
"""Serves the phone panel (panel/) to a browser. Standard library only (decision 0036).

  infra/panel-server.py [--port N] [--bind ADDRESS]

There's no login, so keep the port on the Tailscale network. The page itself then
connects to the world's client port on the same host (see panel/README.md).
"""

import argparse
from functools import partial
from http import HTTPStatus
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

PANEL = Path(__file__).resolve().parent.parent / "panel"
DEFAULT_PORT = 8771

HEADERS = {
    # Phones keep files for a long time otherwise, and would show an old panel after an update.
    "Cache-Control": "no-cache",
    # Nothing from other sites. The world is a WebSocket on this host's other port.
    "Content-Security-Policy": "default-src 'self'; connect-src ws:; frame-ancestors 'none'",
    "X-Content-Type-Options": "nosniff",
}


class Handler(SimpleHTTPRequestHandler):
    extensions_map = SimpleHTTPRequestHandler.extensions_map | {".mjs": "text/javascript", ".svg": "image/svg+xml"}

    def end_headers(self):
        for name, value in HEADERS.items():
            self.send_header(name, value)
        super().end_headers()

    def list_directory(self, path):
        self.send_error(HTTPStatus.NOT_FOUND)


def main():
    parser = argparse.ArgumentParser(description="Serves the phone panel.")
    parser.add_argument("--port", type=int, default=DEFAULT_PORT, help="0 picks any free one")
    parser.add_argument("--bind", default="0.0.0.0", help="the address to listen on (default: all of them)")
    args = parser.parse_args()
    with ThreadingHTTPServer((args.bind, args.port), partial(Handler, directory=PANEL)) as server:
        print(f"panel: http://{args.bind}:{server.server_port}/", flush=True)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass


if __name__ == "__main__":
    main()
