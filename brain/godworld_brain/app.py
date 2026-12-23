"""The brain's web app."""

import asyncio
import contextlib
import logging
import sqlite3
from collections.abc import AsyncIterator

from fastapi import FastAPI, WebSocket

from godworld_brain import content
from godworld_brain.chat import Chats
from godworld_brain.commands import Commands
from godworld_brain.config import Config
from godworld_brain.interpreter import Interpreter
from godworld_brain.llm import LLM, LlamaServer
from godworld_brain.memory import MemoryStore
from godworld_brain.minds import StoredMinds, describe_mind
from godworld_brain.sim_link import SimLink
from godworld_brain.stats import Stats
from godworld_brain.thought_log import ThoughtLog
from godworld_brain.thought_queue import ThoughtQueue

log = logging.getLogger(__name__)


def create_app(config: Config, llm: LLM | None = None) -> FastAPI:
    """Uses the llama.cpp server from `config` unless it's given another model."""
    link = SimLink()

    async def respond(response: dict) -> None:
        await link.send("action_response", response)

    @contextlib.asynccontextmanager
    async def lifespan(app: FastAPI) -> AsyncIterator[None]:
        stats = Stats()
        thought_log = ThoughtLog(config.thought_log)
        server = (
            LlamaServer(
                config.llama_url, config.timeout, on_prompt=stats.add_prompt, patient_seconds=config.patient_timeout
            )
            if llm is None
            else None
        )
        memories = MemoryStore(config.memory_db, config.memory_rules)
        app.state.memories = memories

        async def send_part(part: dict) -> None:
            await link.send("chat_part", part)

        queue = ThoughtQueue(
            llm or server, respond, config.queue_limit, stats=stats, thought_log=thought_log, chats=Chats(send_part)
        )
        interpreter = Interpreter(llm or server, content.load_orders(), content.load_start_minute(), thought_log)
        commands = Commands(interpreter, queue, link.send)

        async def on_hello(hello: dict) -> None:
            # After a crash the world goes on from an older save (sim-brain.md, Crash safety).
            forgotten = memories.roll_back(hello["world_id"], link.tick)
            if forgotten:
                log.info("forgot %d memories from after tick %d", forgotten, link.tick)
            powers = content.load_powers()
            queue.put_when_idle(lambda: interpreter.warm_up(powers))

        async def on_memory(event: dict) -> None:
            try:
                memories.add_event(link.world_id, event, link.tick)
            except sqlite3.Error:
                log.exception("couldn't store the memory %s", event["event_id"])

        sims_gone = 0

        async def on_thought(request: dict) -> None:
            visit = sims_gone
            await queue.add(request, StoredMinds(memories, link.world_id, link.tick, lambda: sims_gone != visit))

        async def on_mind_request(request: dict) -> None:
            await link.send("mind_reply", describe_mind(memories, link.world_id, request))

        async def on_command(command: dict) -> None:
            await commands.on_command(command, link.tick)

        def on_lost() -> None:
            nonlocal sims_gone
            sims_gone += 1
            queue.clear()
            commands.clear()

        link.handlers["hello"] = on_hello
        link.handlers["thought_request"] = on_thought
        link.handlers["memory_event"] = on_memory
        link.handlers["mind_request"] = on_mind_request
        link.handlers["god_command"] = on_command
        link.handlers["command_confirm"] = commands.on_confirm
        link.on_lost = on_lost
        app.state.queue = queue
        thinking = asyncio.create_task(queue.run())
        try:
            yield
        finally:
            thinking.cancel()
            with contextlib.suppress(asyncio.CancelledError):
                await thinking
            memories.close()
            thought_log.close()
            if server is not None:
                await server.close()

    app = FastAPI(title="god-world brain", lifespan=lifespan)
    app.state.config = config
    app.state.sim_link = link

    @app.websocket("/v1/sim")
    async def sim(socket: WebSocket) -> None:
        await link.serve(socket)

    @app.get("/v1/health")
    async def health() -> dict:
        return {"ok": True, "sim_connected": link.is_connected}

    @app.get("/v1/stats")
    async def stats() -> dict:
        queue: ThoughtQueue = app.state.queue
        stats = queue.stats
        return {
            "queue_length": len(queue),
            "last_minutes": stats.report(),
            "dropped_since_start": dict(stats.dropped_by_kind),
        }

    return app
