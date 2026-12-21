"""A brain for tests: takes one sim, checks what it sends against the schemas, and plans every command.

Prints its port, then one JSON line per message from the sim, or a FAIL line. Stops when the sim leaves.
"""

import asyncio
import json
import sys
from pathlib import Path

import websockets

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "contracts"))
from test_messages import SCHEMAS, errors  # noqa: E402


async def main() -> None:
    done = asyncio.Event()

    async def talk(sim: websockets.ServerConnection) -> None:
        async for text in sim:
            message = json.loads(text)
            for error in errors(SCHEMAS, message):
                print(f"FAIL {message.get('type')}: {error}", flush=True)
            print(json.dumps(message), flush=True)
            if message["type"] == "god_command":
                await sim.send(json.dumps(plan(message["body"])))
        done.set()

    async with websockets.serve(talk, "127.0.0.1", 0) as server:
        print(f"port {server.sockets[0].getsockname()[1]}", flush=True)
        await done.wait()


def plan(command: dict) -> dict:
    order = {"scope": command["scope"], "action": "go_to", "target": "well"}
    body = {"re": command["command_id"], "summary": "All 8 villagers walk to the well", "orders": [order]}
    return {"v": 1, "type": "command_plan", "id": "brain-1", "tick": 0, "body": body}


if __name__ == "__main__":
    asyncio.run(main())
