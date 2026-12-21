"""Phase 7's "done when" (decision 0040).

    uv run --frozen python -u infra/phase7_check.py --fast | tee phase7.md

--fast watches a throwaway world without the model until it has seen a courtship, an
engagement, a wedding, a birth, a child coming of age and getting a job, and an elder dying
of old age with a funeral and a grave. Then it checks that each one is in the news, and
the wedding, the birth and the death in the history too. It prints a Markdown report, and
exits with 1 if any part failed.
"""

from dataclasses import dataclass, field

ADULT_AGE = 16  # life_stages.child_below in content/config/world.json
DAY = 1440


@dataclass
class Event:
    """Something the check waits for. `names` are the first names the news has to mention."""

    what: str
    tick: int
    names: list[str]
    history_kind: str | None = None  # the kind it has in the history, if it's kept there
    detail: str = ""


@dataclass
class Tracker:
    """What the world's messages showed. Pure, so it's tested without a world."""

    tick: int = 0
    time_text: str = ""
    start_tick: int | None = None
    people: dict[str, dict] = field(default_factory=dict)  # id -> as in `families`
    history: list[dict] = field(default_factory=list)
    news: list[dict] = field(default_factory=list)
    events: dict[str, Event] = field(default_factory=dict)  # the first of each
    came_of_age: dict[str, int] = field(default_factory=dict)  # id -> tick
    at_funeral: set[str] = field(default_factory=set)  # names of the dead being buried
    graves: dict[str, dict] = field(default_factory=dict)

    def message(self, kind: str, tick: int, body: dict) -> None:
        self.tick = max(self.tick, tick)
        handler = getattr(self, f"_on_{kind}", None)
        if handler is not None:
            handler(tick, body)

    def _seen(self, event: Event) -> None:
        self.events.setdefault(event.what, event)

    def _first(self, person: dict) -> str:
        return person["name"].split(" ")[0]

    def _on_snapshot(self, tick: int, body: dict) -> None:
        if self.start_tick is None:
            self.start_tick = tick
        self.time_text = body["time_text"]
        for villager in body["villagers"]:
            if villager["id"] in self.came_of_age and villager.get("job"):
                person = self.people[villager["id"]]
                self._seen(Event("came of age and got a job", tick, [self._first(person)], detail=villager["job"]))
            activity = villager["activity"]
            if activity.startswith("at the funeral of "):
                self.at_funeral.add(activity.removeprefix("at the funeral of "))

    def _on_families(self, tick: int, body: dict) -> None:
        for person in body["people"]:
            old = self.people.get(person["id"])
            self.people[person["id"]] = person
            partner = person["partner"]
            if partner is not None and (old is None or old["partner"] != partner) and old is not None:
                other = self.people.get(partner["villager_id"])
                names = [self._first(person)] + ([self._first(other)] if other else [])
                what = {"courting": "courtship", "engaged": "engagement"}.get(partner["stage"])
                if what is not None:
                    self._seen(Event(what, tick, names))
            if old is not None and old["age"] < ADULT_AGE <= person["age"] and "died" not in person:
                self.came_of_age.setdefault(person["id"], tick)

    def _on_history(self, tick: int, body: dict) -> None:
        for entry in body["entries"]:
            self.history.append(entry)
            if self.start_tick is None or entry["tick"] < self.start_tick:
                continue
            names = [self._first(self.people[i]) for i in entry["villager_ids"] if i in self.people]
            if entry["kind"] == "wedding":
                self._seen(Event("wedding", entry["tick"], names, "wedding"))
            elif entry["kind"] == "birth":
                self._seen(Event("birth", entry["tick"], names, "birth"))

    def _on_graves(self, tick: int, body: dict) -> None:
        for grave in body["graves"]:
            if grave["id"] in self.graves or grave["cause"] != "old_age":
                continue
            self.graves[grave["id"]] = grave
            if self.start_tick is not None and grave["tick"] >= self.start_tick:
                detail = "with a funeral" if grave["name"] in self.at_funeral else "without anyone at a funeral"
                event = Event("an elder died of old age, with a funeral and a grave", grave["tick"], [], "death")
                event.names, event.detail = [grave["name"].split(" ")[0]], detail
                self._seen(event)

    def _on_news(self, tick: int, body: dict) -> None:
        self.news.extend(body["entries"])

    def is_done(self) -> bool:
        return set(WANTED) <= set(self.events)

    def in_news(self, event: Event) -> bool:
        """Whether the news of that day or a later one names everyone in it."""
        return any(
            entry["tick"] >= event.tick - DAY and all(name in entry["text"] for name in event.names)
            for entry in self.news
        )

    def in_history(self, event: Event) -> bool:
        return any(
            entry["kind"] == event.history_kind
            and entry["tick"] == event.tick
            and all(name in entry["text"] for name in event.names)
            for entry in self.history
        )

    def results(self) -> list[tuple[str, bool, str]]:
        rows = []
        for what in WANTED:
            event = self.events.get(what)
            if event is None:
                rows.append((what.capitalize(), False, "never happened"))
                continue
            parts = [f"tick {event.tick}", "in the news" if self.in_news(event) else "**not in the news**"]
            is_ok = self.in_news(event)
            if event.history_kind is not None:
                is_kept = self.in_history(event)
                parts.append("in the history" if is_kept else "**not in the history**")
                is_ok = is_ok and is_kept
            if event.what.startswith("an elder") and event.detail != "with a funeral":
                is_ok = False
            if event.detail:
                parts.append(event.detail)
            rows.append((what.capitalize(), is_ok, ", ".join(parts)))
        return rows


WANTED = (
    "courtship",
    "engagement",
    "wedding",
    "birth",
    "came of age and got a job",
    "an elder died of old age, with a funeral and a grave",
)
