"""The made-up answers of `make dev`: they always fit the schema."""

import asyncio
import json
from pathlib import Path

import pytest
from godworld_brain import content
from godworld_brain.config import load
from godworld_brain.interpreter import Interpreter
from godworld_brain.llm import Failure, check_answer
from godworld_brain.random_llm import RandomLLM
from godworld_brain.thoughts import answer_schema

EXAMPLES = Path(__file__).resolve().parents[1] / "contracts/examples"
BODIES = {path.stem: json.loads(path.read_text())["body"] for path in sorted(EXAMPLES.glob("*.json"))}
KINDS = ("command", "emergency", "event", "morning_plan", "meeting", "evening_reflection")


def schemas() -> dict[str, dict]:
    found = {}
    for name, body in BODIES.items():
        if name.startswith("thought_request") and "menu" in body:
            for kind in KINDS:
                found[f"{name} {kind}"] = answer_schema(body | {"trigger": {"kind": kind}})
        if name.startswith("god_command"):
            found[name] = Interpreter(RandomLLM(), content.load_orders(), 360).answer_schema(body)
    return found


@pytest.mark.parametrize("schema", [pytest.param(schema, id=name) for name, schema in schemas().items()])
def test_every_answer_fits(schema):
    llm = RandomLLM()
    for _ in range(50):
        answer = asyncio.run(llm.ask([], schema)).answer
        assert not isinstance(check_answer(json.dumps(answer), schema), Failure)


def test_the_same_seed_gives_the_same_answers():
    schema = answer_schema(BODIES["thought_request"])

    def answers(seed: int) -> list:
        llm = RandomLLM(seed)
        return [asyncio.run(llm.ask([], schema)).answer for _ in range(20)]

    assert answers(1) == answers(1)
    assert answers(1) != answers(2)


def test_only_when_asked():
    assert not load([], {}).fake_llm
    assert load(["--fake-llm"], {}).fake_llm
