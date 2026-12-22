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
        return f"this from today: {as_told(max(own, key=lambda m: m.tick).text)}"
    seed = f"{request['request_id']} {request['villager']['id']} {today}"
    pick = _number(seed) % len(SMALL_TALK)
    return SMALL_TALK[pick].format(season=today.split(" ")[0])


# How one of them brings it up, by how they get along. The model hardly varies this by itself: without it, nearly every
# talk was "Ana went to the store". `{other}` is the one they talk to.
FRIENDLY = (
    "asks {other} for help with something to do with",
    "teases {other} about",
    "tells {other} a funny detail about",
    "makes a plan with {other} because of",
    "gives {other} advice about",
    "thanks or praises {other} because of",
    "asks {other} a curious question about",
    "admits a small worry to {other} about",
)
UNFRIENDLY = (
    "complains to {other} about",
    "blames {other} for something to do with",
    "mocks {other} over",
    "argues with {other} about",
)
NEUTRAL = (*FRIENDLY[:1], *FRIENDLY[2:], UNFRIENDLY[0])


def way_of_talking(request: dict) -> str:
    """Such as "Tom teases Ana about". Another one for each talk, and always the same for the same request."""
    if not request.get("others"):
        return "they talk about"
    villager, other = request["villager"], request["others"][0]
    score = other["relationship"]
    mood = request.get("mood") or ("warm" if score >= 0.4 else "tense" if score <= -0.4 else "neutral")
    ways = {"warm": FRIENDLY, "tense": UNFRIENDLY}.get(mood, NEUTRAL)
    pick = _number(f"way {request['request_id']}")
    speaker, listener = (villager, other) if pick % 2 else (other, villager)
    first = [person["name"].split(" ")[0] for person in (speaker, listener)]
    return f"{first[0]} {ways[pick // 2 % len(ways)].format(other=first[1])}"


def _number(seed: str) -> int:
    return int(hashlib.md5(seed.encode()).hexdigest(), 16)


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
