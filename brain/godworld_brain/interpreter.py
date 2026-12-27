"""Reads a typed command into orders and powers, and writes the line that Graeson confirms.

The model only picks from what the command's own menus and villagers allow. The
line is written from the orders and powers, so it always says what will really happen.
"""

from pathlib import Path
from string import Template

from godworld_brain.content import Order
from godworld_brain.llm import LLM, Failure
from godworld_brain.thought_log import ThoughtLog

MINUTES_PER_DAY = 1440
UNIT_MINUTES = {"minutes": 1, "hours": 60, "days": MINUTES_PER_DAY}
MAX_AMOUNT = 1000

CLOCK_TIME = {"type": "string", "pattern": "^([01][0-9]|2[0-3]):[0-5][0-9]$"}

MAX_ORDERS = 8
MAX_POWERS = 8
MAX_GIFT = 1000
MAX_WORDS = 200  # as in use_power.schema.json
MAX_SUMMARY = 300

TEMPLATE = Template((Path(__file__).parent / "command_prompt.txt").read_text())
POWERS = Template((Path(__file__).parent / "command_powers.txt").read_text())


# For everyone, the sim picks the one who goes: a healer, or else the family.
FOR_ONE = ("care_for",)


class CannotDo(Exception):
    """No orders came of the command. The text tells Graeson why."""

    def __init__(self, why: str, is_failure: bool = False) -> None:
        super().__init__(why)
        self.is_failure = is_failure  # the model gave no usable answer


class Interpreter:
    def __init__(
        self, llm: LLM, orders: dict[str, Order], start_minute: int, thought_log: ThoughtLog | None = None
    ) -> None:
        self._llm = llm
        self._thought_log = thought_log
        self._orders = orders
        self._start_minute = start_minute

    async def plan(self, command: dict, tick: int) -> tuple[str, list[dict], list[dict]]:
        """The summary, orders and powers of a command given at `tick`, or CannotDo.

        Costs one model call, which goes in the log.
        """
        messages = [{"role": "user", "content": self.build_prompt(command, tick)}]
        # He'd rather wait than read that it failed: with nothing read ahead it takes a minute (#772).
        reply = await self._llm.ask(messages, self.answer_schema(command), can_wait=True)
        read_back = None  # stays that way if there's a bug
        try:
            read_back, orders, powers = self._read(reply.answer, command, tick)
            return read_back, orders, powers
        except CannotDo as e:
            read_back = str(e)
            raise
        finally:
            if self._thought_log is not None:
                self._thought_log.write_command(command, tick, messages, reply, read_back)

    def _read(self, answer: dict | Failure, command: dict, tick: int) -> tuple[str, list[dict], list[dict]]:
        if isinstance(answer, Failure):
            raise CannotDo(f"I couldn't work that out: {answer.reason}", is_failure=True)
        cannot = " ".join((answer["cannot"] or "").split()).rstrip(".")
        powers = [_power(p) for p in answer.get("powers", [])]
        if not answer["orders"] and not powers:
            raise CannotDo(f"I can't do that yet: {cannot}" if cannot else "I couldn't tell what you want them to do")
        orders = _together([self._order(o, command, tick) for o in answer["orders"]], command)
        self._check_one_each(orders, command)
        said = [self._sentence(o, command, tick) for o in orders] + [_power_text(p, command) for p in powers]
        summary = ". ".join(said)
        if cannot:
            summary += f". Left out: {cannot}"
        if len(summary) > MAX_SUMMARY:
            # Cutting it short would hide part of what gets confirmed.
            raise CannotDo("That's too much for one command. Try fewer orders at once")
        return summary, orders, powers

    async def warm_up(self, powers: list[dict]) -> str:
        """Has the model read what every command begins with, so that the first one doesn't wait for it."""
        beginning = TEMPLATE.template.split("$powers")[0] + _powers_section(powers)
        return "ok" if await self._llm.read_ahead(beginning) else "failed"

    def build_prompt(self, command: dict, tick: int) -> str:
        families: dict[str, list[str]] = {}
        for villager in _in_scope(command):
            families.setdefault(villager["family"], []).append(f"{villager['id']} ({villager['name']})")
        menu = []
        for entry in command["menu"]:
            menu.append(f"- {entry['id']}: {entry['hint']}")
            menu += [f"  - target {t['id']}: {t['label']}" for t in entry.get("targets", [])]
            if "near" in entry:
                menu.append(f"  - near one of: {', '.join(p['id'] for p in entry['near'])}")
        return TEMPLATE.substitute(
            villagers="\n".join(f"- The {name} family: {', '.join(them)}" for name, them in families.items()),
            orders="\n".join(menu),
            powers=_powers_section(command.get("powers", [])),
            places=_powers_places(command.get("powers", [])),
            time=_clock_text(self._minute_of_day(tick)),
            text=command["text"],
        )

    def answer_schema(self, command: dict) -> dict:
        ids = [v["id"] for v in _in_scope(command)]
        who = {"anyOf": [{"const": "everyone"}, {"type": "array", "minItems": 1, "items": {"enum": ids}}]}
        until = {
            "anyOf": [
                {"type": "null"},
                _object({"day": {"enum": ["today", "tomorrow"]}, "time": CLOCK_TIME}),
                _object(
                    {
                        "amount": {"type": "integer", "minimum": 1, "maximum": MAX_AMOUNT},
                        "unit": {"enum": list(UNIT_MINUTES)},
                    }
                ),
            ]
        }
        options = []
        for entry in command["menu"]:
            targets = [t["id"] for t in entry.get("targets", [])]
            fields = {
                "who": who,
                "action": {"const": entry["id"]},
                "target": {"enum": targets} if targets else {"type": "null"},
                "until": until if self._can_wait(entry["id"]) else {"type": "null"},
            }
            if "near" in entry:
                fields["near"] = {"anyOf": [{"type": "null"}, {"enum": [p["id"] for p in entry["near"]]}]}
            options.append(_object(fields))
        cannot = {"anyOf": [{"type": "null"}, {"type": "string", "minLength": 1, "maxLength": 160}]}
        orders = {"type": "array", "maxItems": MAX_ORDERS, "items": {"anyOf": options}}
        # In this order, so that the model settles what can't be done before it picks orders.
        if not command.get("powers"):
            return _object({"cannot": cannot, "orders": orders})
        kinds = [_power_schema(power, command) for power in command["powers"]]
        powers = {"type": "array", "maxItems": MAX_POWERS, "items": {"anyOf": kinds}}
        # And powers before orders: the other way round, it added an order for what a power does already.
        return _object({"cannot": cannot, "powers": powers, "orders": orders})

    def _can_wait(self, action: str) -> bool:
        return action in self._orders and self._orders[action].can_wait

    def _minute_of_day(self, tick: int) -> int:
        return (self._start_minute + tick) % MINUTES_PER_DAY

    def _order(self, answer: dict, command: dict, tick: int) -> dict:
        """One of the model's orders, as the contract writes it."""
        everyone = [v["id"] for v in _in_scope(command)]
        ids = everyone if answer["who"] == "everyone" else [i for i in everyone if i in answer["who"]]
        if answer["action"] in FOR_ONE:
            # Nobody looks after themselves. "Make Hanne better" is for whoever can.
            others = [i for i in everyone if i != answer["target"]]
            ids = [i for i in ids if i != answer["target"]] or others
            everyone = others
        is_all = "all" in command["scope"] and ids == everyone
        order = {
            "scope": {"all": True} if is_all else {"villagers": ids},
            "action": answer["action"],
            "target": answer["target"],
        }
        if "near" in answer:
            order["near"] = answer["near"]
        if answer["until"] is not None:
            order["until_tick"] = self._until_tick(answer["until"], tick)
        return order

    def _until_tick(self, until: dict, tick: int) -> int:
        if "amount" in until:
            return tick + until["amount"] * UNIT_MINUTES[until["unit"]]
        hours, minutes = until["time"].split(":")
        end = tick - self._minute_of_day(tick) + int(hours) * 60 + int(minutes)
        if until["day"] == "tomorrow" or end <= tick:  # "until 06:00", said in the evening
            end += MINUTES_PER_DAY
        return end

    def _check_one_each(self, orders: list[dict], command: dict) -> None:
        seen: set[str] = set()
        for order in orders:
            if "all" in order["scope"] and ("near" in order or order["action"] in FOR_ONE):
                continue  # the sim picks who goes, so there can be several
            ids = {v["id"] for v in _ordered(order, command)}
            if ids & seen:
                raise CannotDo("I can only give each villager one order at a time")
            seen |= ids

    def _sentence(self, order: dict, command: dict, tick: int) -> str:
        if "near" in order:
            return self._building_sentence(order, command)
        villagers = _ordered(order, command)
        is_all = "all" in order["scope"] and len(villagers) > 1
        is_one = len(villagers) == 1 or is_all and order["action"] in FOR_ONE
        who = f"All {len(villagers)} villagers" if is_all else _names(villagers, command)
        if is_all and is_one:
            who = "Someone"
        end = f" until {self._end_text(order['until_tick'], tick)}" if "until_tick" in order else ""
        kind = self._orders.get(order["action"], Order(order["action"], False))
        target = _target_text(order, command, needs_article=kind.target not in ("job", "building", "villager"))
        wording = kind.readback.get(("one" if is_one else "many") + ("_until" if end else ""))
        if wording is None:
            return f"{who}: {kind.label}" + (f", {target}" if target else "") + end
        return f"{who} {wording.replace('{target}', target)}{end}"

    def _building_sentence(self, order: dict, command: dict) -> str:
        """Ends with the sim's own numbers, as they are (decision 0031). When it's for
        everyone, the sim picks who builds."""
        entry = _entry(order, command)
        building = next(t for t in entry["targets"] if t["id"] == order["target"])
        place = next((p["label"] for p in entry["near"] if p["id"] == order["near"]), "")
        near = f" near {_place_text(place, command)}" if place else ""
        what = f"a {building['label']}{near}"
        villagers = _ordered(order, command)
        if "all" in order["scope"]:
            line = f"Build {what}"
        else:
            line = f"{_names(villagers, command)} {'builds' if len(villagers) == 1 else 'build'} {what}"
        return f"{line}: {building['detail']}" if "detail" in building else line

    def _end_text(self, end: int, tick: int) -> str:
        days = (self._start_minute + end) // MINUTES_PER_DAY - (self._start_minute + tick) // MINUTES_PER_DAY
        text = _clock_text(self._minute_of_day(end))
        if days == 1:
            text += " tomorrow"
        elif days > 1:
            text += f" in {days} days"
        return text


def _powers_section(powers: list[dict]) -> str:
    """What the god can do himself, or nothing for a sim that doesn't send it. It's the same for every command: what can
    be done right now comes later, in _powers_places. The ones that aren't always there are the last."""
    if not powers:
        return ""
    lines = []
    for power in sorted(powers, key=lambda power: power["needs"] == "place"):
        wants = {"villager": "a villager's id", "nothing": "null"}.get(power["needs"], "a place's id")
        extra = [f"count: usually {power['count']}"] if "count" in power else []
        extra += [f"{ask}: from the command" for ask in power.get("asks", [])]
        told = "".join(f"; {one}" for one in extra)
        lines.append(f"- {power['id']}: {power['label']}. {power['line']} target: {wants}{told}")
    return POWERS.substitute(powers="\n".join(lines)) + "\n"


def _powers_places(powers: list[dict]) -> str:
    """Where they can be used right now. The places to do something beside are the same for all of these, so they're
    there once."""
    if not powers:
        return ""
    lines = []
    for power in powers:
        if power["needs"] == "place":
            lines.append(f"- {power['id']}: {', '.join(t['id'] + ' (' + t['label'] + ')' for t in power['targets'])}")
    beside = next((p["targets"] for p in powers if p["needs"] == "spot"), [])
    lines.append(f"- everything that's done beside a place: {', '.join(t['id'] for t in beside)}")
    # Said once more right before the command: with the powers so far up, it built monuments instead of hills.
    lines += ["", f"First look for powers in the command: {', '.join(power['id'] for power in powers)}."]
    lines += ["What one of these does is never an order. Only the rest of the command, if there is any, is orders."]
    lines += ['A time in the command goes into "hour" where the power has one: "at 9 tonight" is 21.']
    return "\n## Targets for powers\n\n" + "\n".join(lines) + "\n"


def _power_schema(power: dict, command: dict) -> dict:
    """In the scope of a command are those who get orders. A power can be for anybody."""
    ids = [t["id"] for t in power.get("targets", [])]
    if power["needs"] == "villager":
        ids = [v["id"] for v in command["villagers"]]
    count = {"anyOf": [{"type": "null"}, {"type": "integer", "minimum": 1, "maximum": MAX_GIFT}]}
    words = {"type": "string", "minLength": 1, "maxLength": MAX_WORDS}
    hour = {"anyOf": [{"type": "null"}, {"type": "integer", "minimum": 0, "maximum": 23}]}
    fields = {"power": {"const": power["id"]}, "target": {"enum": ids} if ids else {"type": "null"}}
    fields |= {"count": count} if "count" in power else {}
    fields |= {"text": words} if "text" in power.get("asks", []) else {}
    fields |= {"hour": hour} if "hour" in power.get("asks", []) else {}
    return _object(fields)


def _power(answer: dict) -> dict:
    """As the contract writes it: what isn't said is left out."""
    return {name: value for name, value in answer.items() if value is not None}


def _power_text(power: dict, command: dict) -> str:
    """For example "Gift of wood by the well, 40" or "Heal: Hanne"."""
    kind = next(p for p in command["powers"] if p["id"] == power["power"])
    text = kind["label"]
    if kind["needs"] == "villager":
        text += f": {_names([v for v in command['villagers'] if v['id'] == power['target']], command)}"
    elif "target" in power:
        label = next(t["label"] for t in kind["targets"] if t["id"] == power["target"])
        text += f"{' by' if kind['needs'] == 'spot' else ':'} {_place_text(label, command)}"
    if "count" in kind:
        text += f", {power.get('count', kind['count'])}"
    if "text" in power:
        text += f', "{" ".join(power["text"].split())}"'
    if "hour" in power:
        text += f" at {power['hour']:02d}:00"
    what = kind["line"].split(". ")[0].rstrip(".")
    return f"{text}. {what}, and nothing can undo it" if kind["dangerous"] else text


def _together(orders: list[dict], command: dict) -> list[dict]:
    """The model often writes "Tom and Ana build a house" as an order for each, which would be two houses. Different
    villagers with the same order get it together."""
    joined: list[dict] = []
    for order in orders:
        what = {name: value for name, value in order.items() if name != "scope"}
        new = order["scope"].get("villagers", [])
        for i, earlier in enumerate(joined):
            ids = earlier["scope"].get("villagers", [])
            is_same = {name: value for name, value in earlier.items() if name != "scope"} == what
            if new and ids and is_same and not set(ids) & set(new):
                everyone = [v["id"] for v in command["villagers"] if v["id"] in ids + new]
                joined[i] = {"scope": {"villagers": everyone}} | what
                break
        else:
            joined.append(order)
    return joined


def _in_scope(command: dict) -> list[dict]:
    """The villagers the command may be about."""
    if "all" in command["scope"]:
        return command["villagers"]
    return [v for v in command["villagers"] if v["id"] in command["scope"]["villagers"]]


def _ordered(order: dict, command: dict) -> list[dict]:
    return _in_scope(command | {"scope": order["scope"]})


def _names(villagers: list[dict], command: dict) -> str:
    """First names, or full ones where two villagers share a first name."""
    first_names = [v["name"].split()[0] for v in command["villagers"]]
    names = [v["name"] if first_names.count(v["name"].split()[0]) > 1 else v["name"].split()[0] for v in villagers]
    return names[0] if len(names) == 1 else f"{', '.join(names[:-1])} and {names[-1]}"


def _target_text(order: dict, command: dict, needs_article: bool) -> str:
    """ "The well" as "the well", but "Holt house" as "the Holt house". A job is just "builder", and a
    building just "storehouse"."""
    if order["target"] is None:
        return ""
    label = next(t["label"] for t in _entry(order, command)["targets"] if t["id"] == order["target"])
    return _place_text(label, command) if needs_article else label


def _entry(order: dict, command: dict) -> dict:
    return next(e for e in command["menu"] if e["id"] == order["action"])


def _place_text(label: str, command: dict) -> str:
    label = label.removeprefix("The ").removeprefix("the ")
    if label.split()[0].lower() not in {v["family"] for v in command["villagers"]}:
        label = label[0].lower() + label[1:]
    return f"the {label}"


def _clock_text(minute: int) -> str:
    return f"{minute // 60:02d}:{minute % 60:02d}"


def _object(fields: dict) -> dict:
    return {"type": "object", "additionalProperties": False, "required": list(fields), "properties": fields}
