"""The brain's web app."""

from fastapi import FastAPI, WebSocket

from godworld_brain.config import Config
from godworld_brain.sim_link import SimLink


def create_app(config: Config) -> FastAPI:
    app = FastAPI(title="god-world brain")
    link = SimLink()
    app.state.config = config
    app.state.sim_link = link

    @app.websocket("/v1/sim")
    async def sim(socket: WebSocket) -> None:
        await link.serve(socket)

    @app.get("/v1/health")
    async def health() -> dict:
        return {"ok": True, "sim_connected": link.is_connected}

    return app
