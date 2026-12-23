"""Commands from the sim: plans them, and hands out the orders once Graeson confirms."""

import logging
import time
from collections.abc import Awaitable, Callable
from dataclasses import dataclass

from godworld_brain.interpreter import CannotDo, Interpreter
from godworld_brain.thought_queue import ThoughtQueue

log = logging.getLogger(__name__)

# A plan older than this isn't what Graeson is looking at any more. Placeholder.
PLAN_LIFE_SECONDS = 600.0

TOO_OLD = "That plan got too old. Give the command again"
TOO_BUSY = "There are too many commands waiting. Try again in a minute"


@dataclass(frozen=True)
class _Plan:
    orders: list[dict]
    powers: list[dict]
    made_at: float


class Commands:
    def __init__(
        self,
        interpreter: Interpreter,
        queue: ThoughtQueue,
        send: Callable[[str, dict], Awaitable[bool]],
        clock: Callable[[], float] = time.monotonic,
    ) -> None:
        self._interpreter = interpreter
        self._queue = queue
        self._send = send
        self._clock = clock
        self._plans: dict[str, _Plan] = {}

    async def on_command(self, command: dict, tick: int) -> None:
        """Queues a god_command, ahead of the villagers' thoughts."""

        async def think() -> str:
            return await self._make_plan(command, tick)

        async def drop() -> None:
            await self._give_up(command["command_id"], TOO_BUSY)

        await self._queue.put("command", think, drop)

    async def on_confirm(self, confirm: dict) -> None:
        self._forget_old()
        command_id = confirm["command_id"]
        plan = self._plans.pop(command_id, None)
        if not confirm["confirmed"]:
            return
        if plan is None:
            log.warning("no plan for %s to carry out", command_id)
            await self._give_up(command_id, TOO_OLD)
            return
        powers = {"powers": plan.powers} if plan.powers else {}
        await self._send("god_orders", {"command_id": command_id, "orders": plan.orders} | powers)

    def clear(self) -> None:
        """Forgets every plan. The sim gives up on its commands when the link drops."""
        self._plans.clear()

    async def _make_plan(self, command: dict, tick: int) -> str:
        command_id = command["command_id"]
        try:
            summary, orders, powers = await self._interpreter.plan(command, tick)
        except CannotDo as e:
            await self._give_up(command_id, str(e))
            return "failed" if e.is_failure else "ok"
        except Exception:
            log.exception("bug: couldn't plan %s", command_id)
            await self._give_up(command_id, "The brain hit a bug")
            return "failed"
        self._forget_old()
        self._plans[command_id] = _Plan(orders, powers, self._clock())
        plan = {"re": command_id, "summary": summary, "orders": orders} | ({"powers": powers} if powers else {})
        if not await self._send("command_plan", plan):
            self._plans.pop(command_id, None)
        return "ok"

    async def _give_up(self, command_id: str, why: str) -> None:
        await self._send("command_plan", {"re": command_id, "summary": why[:300], "orders": []})

    def _forget_old(self) -> None:
        oldest = self._clock() - PLAN_LIFE_SECONDS
        self._plans = {i: p for i, p in self._plans.items() if p.made_at >= oldest}
