"""Is a world alive? Connects like the phone alerts do and waits until time has gone on in it.

    uv run --frozen python infra/world_ping.py [--client ws://...] [--brain http://...]

Exits with 0 once two snapshots had different times and the brain answered, else with 1 and why.
It only looks, and as a `watcher` it doesn't wake a world that nobody watches.
"""

import argparse
import asyncio
import json
import sys
import urllib.request

import websockets


async def problem(client: str, seconds: float) -> str:
    first = None
    try:
        async with asyncio.timeout(seconds):
            while True:
                try:
                    async with websockets.connect(client, max_size=None) as ws:
                        hello = {"client_version": "world-ping", "kind": "watcher"}
                        await ws.send(json.dumps({"v": 1, "type": "hello", "id": "ping-1", "tick": 0, "body": hello}))
                        async for raw in ws:
                            message = json.loads(raw)
                            if message["type"] != "snapshot":
                                continue
                            if first is not None and message["tick"] > first:
                                return ""
                            first = message["tick"] if first is None else first
                except (OSError, websockets.WebSocketException):
                    await asyncio.sleep(1)  # it may still be starting
    except TimeoutError:
        return "nobody answers at the world's address" if first is None else f"time stands still at tick {first}"


def brain_problem(url: str) -> str:
    try:
        with urllib.request.urlopen(f"{url}/v1/stats", timeout=10) as reply:
            json.load(reply)
    except (OSError, ValueError) as error:
        return f"the brain doesn't answer: {error}"
    return ""


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--client", default="ws://127.0.0.1:8770/v1/client")
    parser.add_argument("--brain", default="http://127.0.0.1:8765")
    parser.add_argument("--seconds", type=float, default=90, help="how long it may take")
    args = parser.parse_args()
    found = asyncio.run(problem(args.client, args.seconds)) or brain_problem(args.brain)
    print(found or "the world is alive", file=sys.stderr if found else sys.stdout)
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
