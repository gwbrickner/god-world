"""Sim-brain messages (docs/contracts/sim-brain.md), checked against schemas/messages/."""

import json
from pathlib import Path

from jsonschema import Draft202012Validator
from referencing import Registry, Resource

VERSION = 1

# The types each side may send. The schemas don't say which way a message goes.
FROM_SIM = frozenset(
    {"hello", "thought_request", "god_command", "command_confirm", "request_post", "memory_event", "mind_request"}
)
FROM_BRAIN = frozenset({"action_response", "command_plan", "god_orders", "mind_reply", "chat_part"})

SCHEMAS = Path(__file__).resolve().parents[2] / "schemas/messages"


def _load_validators() -> dict[str, Draft202012Validator]:
    schemas = {p.name.removesuffix(".schema.json"): json.loads(p.read_text()) for p in SCHEMAS.glob("*.schema.json")}
    registry = Registry().with_resources((s["$id"], Resource.from_contents(s)) for s in schemas.values())
    return {name: Draft202012Validator(schema, registry=registry) for name, schema in schemas.items()}


_VALIDATORS = _load_validators()


class InvalidMessage(Exception):
    """A message that breaks the contract. The text says how."""


def parse(text: str) -> dict:
    """Reads and checks a message from the sim."""
    try:
        message = json.loads(text, parse_constant=_reject_constant)
    except (ValueError, RecursionError) as e:
        raise InvalidMessage("not valid JSON") from e
    # Before the schema, so that an outdated sim is told what's really wrong.
    if isinstance(message, dict) and "v" in message and message["v"] != VERSION:
        raise InvalidMessage(f"this brain speaks contract version {VERSION}")
    check(message, FROM_SIM)
    return message


def check(message: object, allowed_types: frozenset[str]) -> None:
    """Raises InvalidMessage unless the envelope and body pass, and the type is allowed."""
    _check_schema("envelope", message)
    if message["type"] not in allowed_types:
        raise InvalidMessage(f"{message['type']} goes the other way")
    _check_schema(message["type"], message["body"])


def _check_schema(name: str, value: object) -> None:
    error = next(_VALIDATORS[name].iter_errors(value), None)
    if error is not None:
        raise InvalidMessage(f"{name}{error.json_path.removeprefix('$')}: {error.message}")


def _reject_constant(name: str) -> None:
    raise ValueError(f"{name} isn't JSON")
