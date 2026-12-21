"""The WebSocket that the sim dials. One sim at a time."""

import itertools
import logging
from collections.abc import Awaitable, Callable

from fastapi import WebSocket, WebSocketDisconnect, status

from godworld_brain import messages

log = logging.getLogger(__name__)

# A WebSocket close reason can't be longer.
MAX_REASON_BYTES = 123


class SimLink:
    def __init__(self) -> None:
        # What to do with each type of message, given its body.
        self.handlers: dict[str, Callable[[dict], Awaitable[None]]] = {}
        self.on_lost: Callable[[], None] = lambda: None  # the sim disconnected
        self.tick = 0  # the sim's, as of its last message
        self.world_id = ""  # the world of the last hello
        self._socket: WebSocket | None = None
        self._said_hello = False
        self._ids = itertools.count(1)

    @property
    def is_connected(self) -> bool:
        """Whether a sim is connected and has said hello."""
        return self._said_hello

    async def serve(self, socket: WebSocket) -> None:
        """Talks to a sim until either side hangs up."""
        # Accepted first even when refusing, or the sim couldn't read the reason.
        await socket.accept()
        if self._socket is not None:
            log.warning("refused a second sim")
            # Not 1013 (try again later): Godot rejects that code and loses the reason.
            await _close(socket, status.WS_1008_POLICY_VIOLATION, "another sim is already connected")
            return
        self._socket = socket
        try:
            while True:
                await self._receive(await _read_text(socket))
        except messages.InvalidMessage as e:
            log.warning("closing the connection to the sim: %s", e)
            await _close(socket, status.WS_1008_POLICY_VIOLATION, str(e))
        except WebSocketDisconnect:
            log.info("the sim disconnected")
        finally:
            self._socket = None
            self._said_hello = False
            self.on_lost()

    async def send(self, message_type: str, body: dict) -> bool:
        """Returns whether it was sent. A message that breaks the contract never is."""
        message = {
            "v": messages.VERSION,
            "type": message_type,
            "id": f"brain-{next(self._ids):06d}",
            "tick": self.tick,
            "body": body,
        }
        try:
            messages.check(message, messages.FROM_BRAIN)
        except messages.InvalidMessage as e:
            log.error("bug: not sending an invalid %s: %s", message_type, e)
            return False
        if self._socket is None or not self._said_hello:
            log.warning("no sim to send %s to", message_type)
            return False
        try:
            await self._socket.send_json(message)
        except (WebSocketDisconnect, RuntimeError):  # RuntimeError: already closing
            log.warning("the sim left before %s was sent", message_type)
            return False
        return True

    async def _receive(self, text: str) -> None:
        message = messages.parse(text)
        if message["type"] == "hello":
            if self._said_hello:
                raise messages.InvalidMessage("already said hello")
            self._said_hello = True
            self.world_id = message["body"]["world_id"]
            log.info("sim connected: world %(world_id)s, version %(sim_version)s", message["body"])
        elif not self._said_hello:
            raise messages.InvalidMessage(f"expected hello first, got {message['type']}")
        self.tick = int(message["tick"])
        handler = self.handlers.get(message["type"])
        if handler is not None:
            await handler(message["body"])
        else:
            log.debug("nothing handles %s yet", message["type"])


async def _read_text(socket: WebSocket) -> str:
    frame = await socket.receive()
    if frame["type"] == "websocket.disconnect":
        raise WebSocketDisconnect(frame.get("code", status.WS_1005_NO_STATUS_RCVD))
    if frame.get("text") is None:
        raise messages.InvalidMessage("expected a text frame")
    return frame["text"]


async def _close(socket: WebSocket, code: int, reason: str) -> None:
    short = reason.encode()[:MAX_REASON_BYTES].decode(errors="ignore")
    try:
        await socket.close(code, short)
    except (WebSocketDisconnect, RuntimeError):
        log.info("the sim was already gone")
