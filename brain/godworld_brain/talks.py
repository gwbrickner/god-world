"""What two villagers have to talk about (#354). Chosen by rule: the model still decides what they say."""

import hashlib
from collections.abc import Mapping

from godworld_brain import content
from godworld_brain.memory import Memory
from godworld_brain.minds import Minds

# For when nothing from today is worth telling. Each talk gets one, picked from who talks and when.
SMALL_TALK = (
    "the work they did today",
    "what they want to do this evening",
    "the food in the stores and the next meal",
    "how this {season} is going so far",
    "something nice they'd like to do together",
    "someone in the village they both know",
    "how the village has changed lately",
    "something that went well or badly at work",
)


def to_tell(request: dict, minds: Minds) -> dict[str, list[Memory]]:
    """What each of the two would bring up with the other, by villager id."""
    pair = _pair(request)
    if pair is None:
        return {}
    one, other = pair
    return {one: minds.to_tell(one, other), other: minds.to_tell(other, one)}


def keep_told(request: dict, told: Mapping[str, list[Memory]], minds: Minds) -> None:
    pair = _pair(request)
    if pair is None:
        return
    one, other = pair
    minds.keep_told(one, other, told.get(one, []))
    minds.keep_told(other, one, told.get(other, []))


def topic(request: dict, told: Mapping[str, list[Memory]], minds: Minds) -> str:
    """The newest thing from today that one of them did or saw themselves, or else some small talk."""
    today = _day(request["situation"]["time_text"])
    own = [m for memories in told.values() for m in memories if m.kind != "talk" and minds.is_from_today(m)]
    if own:
        return f"something from today: {as_told(max(own, key=lambda m: m.tick).text)}"
    seed = f"{request['request_id']} {request['villager']['id']} {today}"
    pick = int(hashlib.md5(seed.encode()).hexdigest(), 16) % len(SMALL_TALK)
    return SMALL_TALK[pick].format(season=today.split(" ")[0])


def needs_for_talk(needs: Mapping[str, float]) -> dict[str, float]:
    """Only the urgent ones: villagers talk when they want company, and are tired most evenings, so that isn't news.

    With all of them, nearly every talk was about who looked lonely, and the next one about that talk.
    """
    limits = content.load_need_limits(content.CONTENT)
    return {need: value for need, value in needs.items() if limits.describe(need, value) == "urgent"}


def as_told(text: str) -> str:
    """How they'd say it: nobody tells a neighbor that it went as planned."""
    return text.removesuffix(", as planned")


def _pair(request: dict) -> tuple[str, str] | None:
    others = request.get("others", [])
    return (request["villager"]["id"], others[0]["id"]) if others else None


def _day(time_text: str) -> str:
    return time_text.rsplit(",", 1)[0]
