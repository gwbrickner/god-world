"""What the brain needs from the repo's content/ folder, the same files the sim reads."""

import functools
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
    target: str = ""  # what kind of thing it's about, such as "place" or "job"


@dataclass(frozen=True)
class NeedLimits:
    """Where the sim starts to care about a need. The same comparisons as in sim/routine.gd."""

    act_below: Mapping[str, float]  # by need id
    urgent_below: float

    def describe(self, need: str, value: float) -> str:
        if value < self.urgent_below:
            return "urgent"
        return "a problem" if value < self.act_below.get(need, self.urgent_below) else "fine"


@functools.cache
def load_need_limits(folder: Path) -> NeedLimits:
    """From a content folder, which is read only once."""
    needs = [json.loads(path.read_text()) for path in sorted((folder / "needs").glob("*.json"))]
    urgent_below = json.loads((folder / "config/world.json").read_text())["urgent_need_below"]
    return NeedLimits({need["id"]: need["act_below"] for need in needs}, urgent_below)


@functools.cache
def load_deep_factor() -> int:
    """How many times as much a deep thought may remember and answer (decision 0034)."""
    return int(json.loads((CONTENT / "config/world.json").read_text())["thinking"]["deep_factor"])


@functools.cache
def load_chat_quiet_seconds() -> float:
    """How long the others leave the model to an open chat after the god's last line (#332)."""
    return float(json.loads((CONTENT / "config/world.json").read_text())["chat"]["quiet_seconds"])


@functools.cache
def load_eras() -> dict[str, tuple[str, str]]:
    """What each era is called in a sentence, and how its people see the world, by id."""
    eras = [json.loads(path.read_text()) for path in sorted((CONTENT / "eras").glob("*.json"))]
    return {era["id"]: (era["label"].lower(), era["prompt"]) for era in eras}


def load_orders() -> dict[str, Order]:
    """The things villagers can be ordered to do, by id."""
    orders = [json.loads(path.read_text()) for path in sorted((CONTENT / "orders").glob("*.json"))]
    return {o["id"]: Order(o["label"], o["can_wait"], o.get("readback", {}), o["target"]) for o in orders}


def load_powers() -> list[dict]:
    """What the god can do himself, as in a god_command, without what it can be done to right now."""
    powers = [json.loads(path.read_text()) for path in sorted((CONTENT / "powers").glob("*.json"))]
    fields = ("id", "label", "line", "needs", "dangerous", "asks")
    return [
        {name: power[name] for name in fields if name in power}
        | ({"count": int(next(iter(power["gives"].values())))} if "gives" in power else {})
        for power in powers
    ]


def load_start_minute() -> int:
    """The minute of the day at tick 0."""
    return json.loads((CONTENT / "config/world.json").read_text())["start_minute_of_day"]
