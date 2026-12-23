#!/usr/bin/env python3
"""Serves the phone panel (panel/) to a browser. Standard library only (decision 0036).

  infra/panel-server.py [--port N] [--bind ADDRESS] [--live DIR]

There's no login, so keep the port on the Tailscale network. The page itself then
connects to the world's client port on the same host (see panel/README.md).

With --live, the folder of infra/live.py, the page can also stop updates of the real world and
let them come again (#386). It does what `live.py freeze` and `unfreeze` do, and nothing else.
"""

import argparse
import json
from functools import partial
from http import HTTPStatus
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit

PANEL = Path(__file__).resolve().parent.parent / "panel"
DEFAULT_PORT = 8771
UPDATES = "/updates"
MAX_BODY = 100
WHY = "stopped from the panel"

HEADERS = {
    # Phones keep files for a long time otherwise, and would show an old panel after an update.
    "Cache-Control": "no-cache",
    # Nothing from other sites. The world is a WebSocket on this host's other port, and `self` is for /updates.
    "Content-Security-Policy": "default-src 'self'; connect-src 'self' ws:; frame-ancestors 'none'",
    "X-Content-Type-Options": "nosniff",
}


class Handler(SimpleHTTPRequestHandler):
    extensions_map = SimpleHTTPRequestHandler.extensions_map | {".mjs": "text/javascript", ".svg": "image/svg+xml"}

    def end_headers(self):
        for name, value in HEADERS.items():
            self.send_header(name, value)
        super().end_headers()

    def __init__(self, *args, live=None, **more):
        self.live = live
        super().__init__(*args, **more)

    def list_directory(self, path):
        self.send_error(HTTPStatus.NOT_FOUND)

    def do_GET(self):
        if self.path == UPDATES and self.live is not None:
            self._say_updates()
        else:
            super().do_GET()

    def do_POST(self):
        """{"frozen": true} stops updates, and false lets them come again."""
        if self.path != UPDATES or self.live is None:
            self.send_error(HTTPStatus.NOT_FOUND)
            return
        # Only our own page: another site's can't send JSON here, and its origin is another one.
        is_ours = urlsplit(self.headers.get("Origin", "")).netloc == self.headers.get("Host")
        if not is_ours or self.headers.get("Content-Type") != "application/json":
            self.send_error(HTTPStatus.FORBIDDEN)
            return
        try:
            size = int(self.headers.get("Content-Length", ""))
            wanted = json.loads(self.rfile.read(size)) if 0 < size <= MAX_BODY else None
        except ValueError:
            wanted = None
        if wanted not in ({"frozen": True}, {"frozen": False}) or not isinstance(wanted["frozen"], bool):
            self.send_error(HTTPStatus.BAD_REQUEST)
            return
        frozen = self.live / "frozen"
        if not wanted["frozen"]:
            frozen.unlink(missing_ok=True)
        elif not frozen.exists():  # who stopped them first had a reason
            frozen.write_text(WHY + "\n")
        self._say_updates()

    def _say_updates(self):
        frozen, current = self.live / "frozen", self.live / "current"
        try:
            why = frozen.read_text().strip()
        except FileNotFoundError:
            why = None
        answer = {"frozen": why is not None, "why": why or "", "version": ""}
        if current.is_symlink():
            answer["version"] = current.resolve().name[:7]
        body = json.dumps(answer).encode()
        self.send_response(HTTPStatus.OK)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


def main():
    parser = argparse.ArgumentParser(description="Serves the phone panel.")
    parser.add_argument("--port", type=int, default=DEFAULT_PORT, help="0 picks any free one")
    parser.add_argument("--bind", default="0.0.0.0", help="the address to listen on (default: all of them)")
    parser.add_argument("--live", type=Path, help="the real world's folder, for the switch that stops updates")
    args = parser.parse_args()
    with ThreadingHTTPServer((args.bind, args.port), partial(Handler, directory=PANEL, live=args.live)) as server:
        print(f"panel: http://{args.bind}:{server.server_port}/", flush=True)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass


if __name__ == "__main__":
    main()
