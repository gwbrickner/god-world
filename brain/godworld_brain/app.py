"""The brain's web app."""

import asyncio
import contextlib
from collections.abc import AsyncIterator

from fastapi import FastAPI, WebSocket

from godworld_brain.config import Config
from godworld_brain.llm import LLM, LlamaServer
from godworld_brain.sim_link import SimLink
from godworld_brain.thought_queue import ThoughtQueue


def create_app(config: Config, llm: LLM | None = None) -> FastAPI:
    """Uses the llama.cpp server from `config` unless it's given another model."""
    link = SimLink()

    async def respond(response: dict) -> None:
        await link.send("action_response", response)

    @contextlib.asynccontextmanager
    async def lifespan(app: FastAPI) -> AsyncIterator[None]:
        server = LlamaServer(config.llama_url) if llm is None else None
        queue = ThoughtQueue(llm or server, respond, config.queue_limit)
        link.handlers["thought_request"] = queue.add
        link.on_lost = queue.clear
        app.state.queue = queue
        thinking = asyncio.create_task(queue.run())
        try:
            yield
        finally:
            thinking.cancel()
            with contextlib.suppress(asyncio.CancelledError):
                await thinking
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
        return {"queue_length": len(queue), "last_minutes": queue.stats.report()}

    return app
