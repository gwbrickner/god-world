"""A brain for tests: takes one sim and checks what it sends. Plans every command, and orders what's confirmed.

Prints its port, then one JSON line per message from the sim, or a FAIL line. Stops when the sim leaves.
"""

import asyncio
import json
import sys
from pathlib import Path

import websockets

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "contracts"))
from test_messages import SCHEMAS, errors  # noqa: E402

ORDER = {"scope": {"all": True}, "action": "go_to", "target": "well"}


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
            if message["type"] == "thought_request" and message["body"]["trigger"]["kind"] == "chat":
                for one in talk_in_parts(message["body"]):
                    await sim.send(json.dumps(one))
                    await asyncio.sleep(0.3)
            if message["type"] == "mind_request":
                await sim.send(json.dumps(mind(message["body"])))
            if message["type"] == "command_confirm" and message["body"]["confirmed"]:
                await sim.send(json.dumps(orders(message["body"])))
        done.set()

    async with websockets.serve(talk, "127.0.0.1", 0) as server:
        print(f"port {server.sockets[0].getsockname()[1]}", flush=True)
        await done.wait()


def plan(command: dict) -> dict:
    body = {"re": command["command_id"], "summary": "All 8 villagers walk to the well", "orders": [ORDER]}
    return {"v": 1, "type": "command_plan", "id": "brain-1", "tick": 0, "body": body}


def talk_in_parts(request: dict) -> list[dict]:
    """What they say so far, twice, and then the whole of it. A talk that's over gets what it was about."""
    re, who = request["request_id"], request["villager"]["id"]
    if request["chat"].get("ended"):
        parts, chat = [], {"about": "the well", "tone": "neutral"}
    else:
        parts, chat = ["The well", "The well is"], {"says": "The well is fine.", "asks": False}
    messages = [("chat_part", {"re": re, "villager_id": who, "so_far": part}) for part in parts]
    messages.append(("action_response", {"re": re, "status": "ok", "chat": chat}))
    return [{"v": 1, "type": t, "id": f"brain-4{i}", "tick": 0, "body": b} for i, (t, b) in enumerate(messages)]


def mind(request: dict) -> dict:
    body = {
        "re": request["request_id"],
        "villager_id": request["villager_id"],
        "thought": "I could use a walk",
        "memories": [{"tick": 0, "text": "Woke up early"}],
        "reflection": {"tick": 0, "text": "Yesterday was a good day."},
    }
    return {"v": 1, "type": "mind_reply", "id": "brain-3", "tick": 0, "body": body}


def orders(confirm: dict) -> dict:
    body = {"command_id": confirm["command_id"], "orders": [ORDER]}
    return {"v": 1, "type": "god_orders", "id": "brain-2", "tick": 0, "body": body}


if __name__ == "__main__":
    asyncio.run(main())
