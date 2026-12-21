"""What the brain needs from the repo's content/ folder, the same files the sim reads."""

import json
from collections.abc import Mapping
from dataclasses import dataclass, field
from pathlib import Path

CONTENT = Path(__file__).resolve().parents[2] / "content"


@dataclass(frozen=True)
class Order:
    label: str
    can_wait: bool  # may have an end time
    readback: Mapping[str, str] = field(default_factory=dict)  # how a plan words it (see order.schema.json)


def load_orders() -> dict[str, Order]:
    """The things villagers can be ordered to do, by id."""
    orders = [json.loads(path.read_text()) for path in sorted((CONTENT / "orders").glob("*.json"))]
    return {o["id"]: Order(o["label"], o["can_wait"], o.get("readback", {})) for o in orders}


def load_start_minute() -> int:
    """The minute of the day at tick 0."""
    return json.loads((CONTENT / "config/world.json").read_text())["start_minute_of_day"]
