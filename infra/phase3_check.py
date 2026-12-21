"""Phase 3's "done when" on the staging world (issue #77). Not run in CI: it
needs the real world, brain and model.

    uv run --frozen python infra/phase3_check.py             # the well check
    uv run --frozen python infra/phase3_check.py --readbacks 5

The well check connects as a PC client, types "everyone go to the well",
confirms the plan and waits until every villager has reached the well, then prints
the times and the brain's /v1/stats. --readbacks N sends each command in
COMMANDS N times, prints every read-back and cancels each plan, so nothing in
the world changes.
"""

import argparse
import asyncio
import itertools
import json
import time
import urllib.request

import websockets

CLIENT = "ws://127.0.0.1:8770/v1/client"
STATS = "http://127.0.0.1:8765/v1/stats"
WELL_COMMAND = "everyone go to the well"
# #135's table, run again to see how often the read-back is what was meant.
COMMANDS = [
    "everyone go to the well",
    "The Holts wait at the well until noon",
    "Ana go to the food store and Jory stay home for two hours",
    "never mind, get back to what you were doing",
    "go to the well and then build a boat",
    "build a bakery next to the well",
    "kill Tom",
    "make it rain",
]
WAIT_S = 600  # the model is slow on CPU; a plan or a walk shouldn't take longer

ids = (f"check-{n}" for n in itertools.count(1))


def envelope(kind: str, body: dict) -> str:
    return json.dumps({"v": 1, "type": kind, "id": next(ids), "tick": 0, "body": body})


async def next_of(ws, kind: str, match=lambda body: True) -> dict:
    """The next message of a kind whose body matches, within WAIT_S."""
    deadline = time.monotonic() + WAIT_S
    while (left := deadline - time.monotonic()) > 0:
        message = json.loads(await asyncio.wait_for(ws.recv(), left))
        if message["type"] == kind and match(message["body"]):
            return message
    raise TimeoutError(f"no {kind} within {WAIT_S} s")


async def plan(ws, text: str) -> tuple[str, dict, float]:
    """Sends a command and returns its id, its planned or failed status, and the seconds it took."""
    start = time.monotonic()
    await ws.send(envelope("command", {"text": text, "scope": {"all": True}}))
    thinking = await next_of(ws, "command_status", lambda b: b["status"] in ("thinking", "failed"))
    command_id = thinking["body"]["command_id"]
    status = thinking
    if thinking["body"]["status"] == "thinking":
        status = await next_of(
            ws, "command_status", lambda b: b["command_id"] == command_id and b["status"] in ("planned", "failed")
        )
    return command_id, status["body"], time.monotonic() - start


async def well_check(ws) -> None:
    command_id, status, plan_s = await plan(ws, WELL_COMMAND)
    print(f"plan after {plan_s:.1f} s: {status['status']}: {status.get('summary') or status.get('detail')}")
    if status["status"] != "planned":
        raise SystemExit("FAIL: no plan")
    start = time.monotonic()
    await ws.send(envelope("command_confirm", {"command_id": command_id, "confirmed": True}))
    done = await next_of(ws, "command_status", lambda b: b["command_id"] == command_id and b["status"] != "planned")
    print(
        f"after the confirm, {time.monotonic() - start:.1f} s: "
        f"{done['body']['status']} {done['body'].get('detail', '')}"
    )
    # Decision 0020: an order ends on arrival and the routine takes over, so at
    # a mealtime or bedtime villagers leave the well again at once. What counts
    # is that every one of them got there.
    arrived: dict[str, float] = {}
    everyone: set[str] = set()

    def seen(body: dict) -> bool:
        for villager in body["villagers"]:
            everyone.add(villager["id"])
            if villager["place"] == "well" and villager["id"] not in arrived:
                arrived[villager["id"]] = time.monotonic() - start
                print(f"  {villager['id']} at the well, {arrived[villager['id']]:.1f} s ({body['time_text']})")
        return bool(everyone) and set(arrived) == everyone

    await next_of(ws, "snapshot", seen)
    last = max(arrived.values())
    print(
        f"all {len(everyone)} villagers reached the well {last:.1f} s after the confirm, "
        f"{plan_s + last:.1f} s after typing"
    )


async def readbacks(ws, times: int) -> None:
    for text in COMMANDS:
        print(f"\n{text!r}")
        for _ in range(times):
            command_id, status, plan_s = await plan(ws, text)
            print(f"  {plan_s:5.1f} s  {status['status']:8} {status.get('summary') or status.get('detail')}")
            if status["status"] == "planned":
                await ws.send(envelope("command_confirm", {"command_id": command_id, "confirmed": False}))
                await next_of(ws, "command_status", lambda b, c=command_id: b["command_id"] == c)


async def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--readbacks", type=int, metavar="N", help="send each command N times and cancel")
    parser.add_argument("--client", default=CLIENT, help=f"the world's client address (default {CLIENT})")
    parser.add_argument("--stats", default=STATS, help=f"the brain's stats address (default {STATS})")
    args = parser.parse_args()
    async with websockets.connect(args.client, max_size=None) as ws:
        await ws.send(envelope("hello", {"client_version": "phase3-check"}))
        await next_of(ws, "welcome")
        if args.readbacks:
            await readbacks(ws, args.readbacks)
        else:
            await well_check(ws)
    with urllib.request.urlopen(args.stats, timeout=10) as response:
        print("\n/v1/stats:", json.dumps(json.load(response), indent=1))


if __name__ == "__main__":
    asyncio.run(main())
