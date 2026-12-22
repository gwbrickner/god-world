"""The brain with a scripted model, for `phase7_check.py --fast` (#295). Never a real model.

    uv run --frozen python infra/phase7_brain.py --port 0 --memory-db M --thought-log T

Everything in the brain is real except the model. Every talk goes warmly, so that people come
to like each other. The script says yes to every courtship and proposal it's asked about,
never proposes a building, takes the first child's name it's offered, and writes the day's
news from that day's lines, life events first. Every other answer is made up from the
schema, the same way each time.
"""

import logging
import os
import sys
from pathlib import Path

import uvicorn

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "brain"))

from godworld_brain.app import create_app  # noqa: E402
from godworld_brain.config import load  # noqa: E402
from godworld_brain.fake_llm import FakeLLM  # noqa: E402
from godworld_brain.news import MAX_NEWS  # noqa: E402
from godworld_brain.random_llm import RandomLLM  # noqa: E402

# The lines a day's news has to tell first, so that none of them is cut off.
FIRST = ("born", "married", "died", "came of age", "buried", "court", "engaged")
SAYS_YES = ("accept", "court", "propose")


def news_of(prompt: str) -> str:
    """The day's lines, life events first, as many whole ones as fit."""
    day = prompt.split("## What happened on", 1)[-1]
    lines = [line.removeprefix("- ") for line in day.split("\n") if line.startswith("- ")]
    lines.sort(key=lambda line: not any(word in line for word in FIRST))
    news = ""
    for line in lines:
        more = f"{news} {line}." if news else f"{line}."
        if len(more) > MAX_NEWS:
            break
        news = more
    return news or "A quiet day."


def courtship_of(schema: dict) -> dict | None:
    for option in schema["anyOf"]:
        choice = option.get("properties", {}).get("choice", {}).get("const")
        if choice in SAYS_YES:
            return {"choice": choice, "villager_id": option["properties"]["villager_id"]["const"]}
    return None


def scripted() -> FakeLLM:
    made_up = RandomLLM(seed=7)

    def answer(messages: list[dict], schema: dict) -> dict:
        if "anyOf" in schema:  # a thought's answer: one of the menu's actions
            schema = made_up._random.choice(schema["anyOf"])
        fields = schema.get("properties", {})
        if "news" in fields:
            return {"news": news_of(messages[-1]["content"])}
        result = made_up._make(schema)
        if "tone" in fields:
            result["tone"] = "warm"
        if "courtship" in fields:
            result["courtship"] = courtship_of(fields["courtship"])
        if "propose" in fields:
            result["propose"] = None
        if "child_name" in fields:
            result["child_name"] = fields["child_name"]["enum"][0]
        return result

    return FakeLLM(answer)


def main() -> None:
    config = load(sys.argv[1:], os.environ)
    logging.basicConfig(level=logging.INFO, format="%(levelname)s: %(message)s")
    uvicorn.run(create_app(config, scripted()), host=config.host, port=config.port)


if __name__ == "__main__":
    main()
