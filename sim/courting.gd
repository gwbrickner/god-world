extends RefCounted
## How two villagers become a couple (decision 0040): one asks the other to court, later one
## proposes, and then there's a wedding at the well. They ask and answer in their morning
## plans, so it costs no thoughts of its own. Who is a couple and at what stage is kept in
## relationships.gd, and here is everything else about it.

const Families := preload("res://families.gd")
const Households := preload("res://households.gd")
const Relationships := preload("res://relationships.gd")
const Villager := preload("res://villager.gd")
const Wording := preload("res://wording.gd")

## What someone can ask.
const COURT := "court"
const PROPOSE := "propose"

## What else they can do about it.
const ACCEPT := "accept"
const DECLINE := "decline"
const END := "end"

## The god's orders about it.
const FORBID := "forbid_match"
const ALLOW := "allow_match"

## What can happen to a pair, for the `courtship` signal of the world.
const STARTED := "started"
const GOT_ENGAGED := "engaged"
const TURNED_DOWN := "turned_down"
const PROPOSAL_DECLINED := "proposal_declined"
const ENDED := "ended"
const FADED := "faded"
const FORBIDDEN := "forbidden"
const ALLOWED := "allowed"

## How many mornings someone has to answer. After that the question is forgotten.
const MORNINGS_TO_ANSWER := 2

## What everyone does while there's a wedding.
const WEDDING := "wedding"

## So many minutes before, the couple and the guests set off, so that everybody is there (#470).
const COMES_EARLY := 15

## What the contract allows.
const MAX_ASK := 10

const MINUTES_PER_DAY := 1440
const HOUR := 60
const WELL := "well"

## The weddings are when work is over, so that everyone is free.
var _wedding_minute := 0

var _rules: Dictionary

## Open questions: `from`, `to`, `step` and the `day` it was asked.
var _asked: Array[Dictionary] = []

## "from to" -> the tick from which they can ask that one again.
var _blocked: Dictionary[String, int] = {}

## Pairs that the god forbade, both ids in order.
var _forbidden: Dictionary[String, bool] = {}

## A courting pair -> the tick it began, and an engaged one -> the tick of the wedding.
var _since: Dictionary[String, int] = {}


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["courting"]
	var end: String = config["work_hours"]["end"]
	_wedding_minute = int(end.get_slice(":", 0)) * 60 + int(end.get_slice(":", 1))


## Once a tick.
func step(world: RefCounted) -> void:
	var today: int = world.calendar.days_elapsed(world.tick)
	_asked = _asked.filter(
		func(one: Dictionary) -> bool: return today <= one["day"] + MORNINGS_TO_ANSWER
	)
	for pair: Array in couples(world):
		var a: Villager = world.entities[pair[0]]
		var b: Villager = world.entities[pair[1]]
		if world.relationships.score(a, b) < _rules["ends_below"]:
			_part(a, b, FADED, world)
		elif pair[2] == Relationships.ENGAGED:
			_wed(a, b, world)


## Every pair that is courting or engaged, as [id, id, stage].
func couples(world: RefCounted) -> Array:
	return world.relationships.save_stage_rows().filter(
		func(row: Array) -> bool: return row[2] != Relationships.MARRIED
	)


## Who is getting married right now, or in the next `ahead` minutes, as [Villager, Villager] each.
func weddings(world: RefCounted, ahead := 0) -> Array:
	var found := []
	for pair: Array in couples(world):
		if (
			pair[2] == Relationships.ENGAGED
			and world.tick + ahead >= _since.get(_key(pair[0], pair[1]), INF)
		):
			found.append([world.entities[pair[0]], world.entities[pair[1]]])
	return found


## As `wedding` in a snapshot, from an hour before it until it's over, or {}.
func describe_wedding(world: RefCounted) -> Dictionary:
	for pair: Array in couples(world):
		var start: int = _since.get(_key(pair[0], pair[1]), 0)
		if pair[2] == Relationships.ENGAGED and world.tick >= start - HOUR and start > 0:
			return {
				"place": WELL,
				"villager_ids": [pair[0], pair[1]],
				"start_tick": start,
				"until_tick": start + int(_rules["wedding_minutes"]),
			}
	return {}


## Nobody gets married before this tick: a wedding that would begin until then waits some days.
func put_off_weddings(until: int, world: RefCounted) -> void:
	for pair: Array in couples(world):
		var key := _key(pair[0], pair[1])
		if pair[2] == Relationships.ENGAGED and key in _since:
			while _since[key] < until:
				_since[key] += MINUTES_PER_DAY


## Who they're courting or engaged to, or null.
func sweetheart_of(villager: Villager, world: RefCounted) -> Villager:
	if world.relationships.stage_of(villager.id) in ["", Relationships.MARRIED]:
		return null
	return world.entities[world.relationships.partner_of(villager.id)]


## Who they go along with in their free time: their sweetheart, if both are free. They take
## turns by the day in who decides where to go. Null if it's their turn.
func date_of(villager: Villager, world: RefCounted) -> Villager:
	var other := sweetheart_of(villager, world)
	if other == null or other.is_unwell or not other.order.is_empty():
		return null
	var is_first_today: bool = world.calendar.days_elapsed(world.tick) % 2 == 0
	var decides := is_first_today == (villager.id < other.id)
	return null if decides or other.activity not in ["idle", "wander"] else other


## What they can do about it this morning, as `courtship` in a thought_request. {} for nothing.
func offer(villager: Villager, world: RefCounted) -> Dictionary:
	var made := {}
	if villager.age < _rules["courting_age"]:
		return made
	var ask := _whom_to_ask(villager, world)
	if not ask.is_empty():
		made["ask"] = ask
	for one in _asked:
		if one["to"] == villager.id and _can_still_be(one, world):
			made["answer"] = _about(world.entities[one["from"]]).merged({"step": one["step"]})
			break
	var other := sweetheart_of(villager, world)
	if other != null:
		made["can_end"] = _about(other)
	return made


## Does what they chose in their morning plan. Returns false, changing nothing, if that wasn't
## on offer or isn't possible anymore.
func choose(villager: Villager, choice: String, other_id: String, world: RefCounted) -> bool:
	var on_offer := offer(villager, world)
	var other := world.entities.get(other_id) as Villager
	var is_asked_by_other: bool = on_offer.get("answer", {}).get("id") == other_id
	if choice in [ACCEPT, DECLINE] and is_asked_by_other:
		_answer(villager, other, on_offer["answer"]["step"], choice == ACCEPT, world)
		return true
	if choice == END and on_offer.get("can_end", {}).get("id") == other_id:
		_part(villager, other, ENDED, world)
		return true
	var can_ask: bool = on_offer.get("ask", []).any(
		func(one: Dictionary) -> bool: return one["id"] == other_id and one["step"] == choice
	)
	if can_ask:
		var day: int = world.calendar.days_elapsed(world.tick)
		_asked.append({"from": villager.id, "to": other_id, "step": choice, "day": day})
	return can_ask


## Why the god can't give one of the two orders about a pair, or "".
func problem_with(order_id: String, a: Villager, b: Villager, world: RefCounted) -> String:
	if order_id == ALLOW:
		var is_forbidden := _key(a.id, b.id) in _forbidden
		return "" if is_forbidden else "nobody forbade %s and %s to court" % [a.name, b.name]
	if world.relationships.partner_of(a.id) == b.id:
		if world.relationships.stage_of(a.id) == Relationships.MARRIED:
			return "%s and %s are already married" % [a.name, b.name]
	return ""


## Whether the god forbade them a match with anyone.
func has_forbidden_match(villager: Villager) -> bool:
	return _forbidden.keys().any(func(pair: String) -> bool: return villager.id in pair.split(" "))


func forbid(a: Villager, b: Villager, world: RefCounted) -> void:
	_forbidden[_key(a.id, b.id)] = true
	_drop_between(a, b)
	if sweetheart_of(a, world) == b:
		_clear(a, b, world)
	world.courtship.emit(world, a, b, FORBIDDEN)


func allow(a: Villager, b: Villager, world: RefCounted) -> void:
	_forbidden.erase(_key(a.id, b.id))
	world.courtship.emit(world, a, b, ALLOWED)


## Someone died, and nothing here is about them anymore.
func forget(id: String) -> void:
	_drop_questions([id])
	for kept: Dictionary in [_blocked, _forbidden, _since]:
		for pair: String in kept.keys():
			if id in pair.split(" "):
				kept.erase(pair)


## Everything as rows of [what, ids, number], in a fixed order.
func save_rows() -> Array:
	var rows := []
	for one in _asked:
		rows.append([one["step"], "%s %s" % [one["from"], one["to"]], one["day"]])
	for what: String in ["blocked", "forbidden", "since"]:
		var kept: Dictionary = {"blocked": _blocked, "forbidden": _forbidden, "since": _since}[what]
		var pairs := kept.keys()
		pairs.sort()
		for pair: String in pairs:
			rows.append([what, pair, int(kept[pair])])
	return rows


func load_rows(rows: Array) -> void:
	_asked.clear()
	_blocked.clear()
	_forbidden.clear()
	_since.clear()
	for row: Array in rows:
		var number := int(row[2])
		match row[0]:
			"blocked":
				_blocked[row[1]] = number
			"forbidden":
				_forbidden[row[1]] = true
			"since":
				_since[row[1]] = number
			_:
				var ids: PackedStringArray = row[1].split(" ")
				_asked.append({"from": ids[0], "to": ids[1], "step": row[0], "day": number})


## Whom they can ask to court or propose to, the ones they like most first. One question at
## a time.
func _whom_to_ask(villager: Villager, world: RefCounted) -> Array:
	if _asked.any(func(one: Dictionary) -> bool: return one["from"] == villager.id):
		return []
	var stage: String = world.relationships.stage_of(villager.id)
	var ranked := []
	for other: Villager in world.entities_of("villager"):
		if other == villager:
			continue
		var question := {"from": villager.id, "to": other.id, "step": PROPOSE if stage else COURT}
		if _is_asked(other, villager) or not _can_still_be(question, world):
			continue
		if _blocked.get("%s %s" % [villager.id, other.id], 0) > world.tick:
			continue
		var score: float = world.relationships.score(villager, other)
		var enough: float = (
			_rules["courting_from"] + world.feuds.extra_for_courting(villager, other)
		)
		if not stage and score < enough:
			continue
		if stage and world.tick < _since.get(_key(villager.id, other.id), 0) + _days("min_days"):
			continue
		ranked.append([-score, other.id, _about(other).merged({"step": question["step"]})])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return a.slice(0, 2) < b.slice(0, 2))
	return ranked.slice(0, MAX_ASK).map(func(row: Array) -> Dictionary: return row[2])


## Whether two people could marry one day, whatever they feel now: free, not close kin, and not
## too far apart in age. Children count too.
func could_marry(a: Villager, b: Villager, world: RefCounted) -> bool:
	return (
		world.relationships.stage_of(a.id).is_empty()
		and world.relationships.stage_of(b.id).is_empty()
		and absf(a.age - b.age) <= _rules["max_age_gap"]
		and not Families.are_related(a, b, world)
	)


func most_years_apart() -> float:
	return _rules["max_age_gap"]


func _is_asked(from: Villager, to: Villager) -> bool:
	return _asked.any(
		func(one: Dictionary) -> bool: return one["from"] == from.id and one["to"] == to.id
	)


## Whether a question makes sense right now. Nobody asks someone who is engaged or married, but
## someone who is only courting can still be won over.
func _can_still_be(question: Dictionary, world: RefCounted) -> bool:
	var from := world.entities.get(question["from"]) as Villager
	var to := world.entities.get(question["to"]) as Villager
	if from == null or to == null or _key(from.id, to.id) in _forbidden:
		return false
	var are_courting: bool = (
		world.relationships.partner_of(from.id) == to.id
		and world.relationships.stage_of(from.id) == Relationships.COURTING
	)
	if question["step"] == PROPOSE:
		return are_courting
	return (
		minf(from.age, to.age) >= _rules["courting_age"]
		and absf(from.age - to.age) <= _rules["max_age_gap"]
		and world.relationships.stage_of(from.id).is_empty()
		and world.relationships.stage_of(to.id) in ["", Relationships.COURTING]
		and not Families.are_related(from, to, world)
	)


func _answer(
	villager: Villager, asker: Villager, step: String, is_yes: bool, world: RefCounted
) -> void:
	if not is_yes:
		_asked = _asked.filter(
			func(one: Dictionary) -> bool:
				return one["from"] != asker.id or one["to"] != villager.id
		)
		_blocked["%s %s" % [asker.id, villager.id]] = world.tick + _days("retry_days")
		var event := TURNED_DOWN if step == COURT else PROPOSAL_DECLINED
		world.courtship.emit(world, asker, villager, event)
		return
	var left := sweetheart_of(villager, world)
	if step == COURT and left != null:
		_part(villager, left, ENDED, world)
	_drop_questions([villager.id, asker.id])
	var stage := Relationships.COURTING if step == COURT else Relationships.ENGAGED
	world.relationships.set_stage(asker.id, villager.id, stage)
	_since[_key(asker.id, villager.id)] = world.tick if step == COURT else _wedding_day(world)
	world.courtship.emit(world, asker, villager, STARTED if step == COURT else GOT_ENGAGED)


## When work ends, so many days from today.
func _wedding_day(world: RefCounted) -> int:
	var minute: int = world.calendar.minute_of_day(world.tick)
	return world.tick - minute + _days("engaged_days") + _wedding_minute


## They're married once the hour is over. If one of the two couldn't be there, it's put off
## by a day.
func _wed(a: Villager, b: Villager, world: RefCounted) -> void:
	var key := _key(a.id, b.id)
	if world.tick < _since.get_or_add(key, _wedding_day(world)) + int(_rules["wedding_minutes"]):
		return
	if a.activity != WEDDING or b.activity != WEDDING:
		_since[key] += MINUTES_PER_DAY
		return
	_clear(a, b, world)
	_drop_questions([a.id, b.id])
	world.relationships.set_stage(a.id, b.id, Relationships.MARRIED)
	var guests: Array = world.entities_of("villager").filter(
		func(one: Villager) -> bool: return one.activity == WEDDING and one not in [a, b]
	)
	world.wedding.emit(world, a, b, guests)
	var line := "%s and %s got married" % [Wording.name_of(a, world), Wording.name_of(b, world)]
	world.happenings.tell("wedding", line, [a.id, b.id], world, {"where": a.place, "near": guests})
	world.feuds.on_wedding(a, b, world)
	world.belongings.may_make_keepsake(a, "the wedding", world)
	Households.move_in(a, b, true, world)


func _part(a: Villager, b: Villager, event: String, world: RefCounted) -> void:
	if event == ENDED and world.relationships.stage_of(a.id) == Relationships.ENGAGED:
		world.feuds.broke_engagement(a, b, world)
	_clear(a, b, world)
	_drop_between(a, b)
	world.courtship.emit(world, a, b, event)


## They're no couple anymore.
func _clear(a: Villager, b: Villager, world: RefCounted) -> void:
	world.relationships.set_stage(a.id, b.id, "")
	_since.erase(_key(a.id, b.id))


func _drop_between(a: Villager, b: Villager) -> void:
	_asked = _asked.filter(
		func(one: Dictionary) -> bool: return _key(one["from"], one["to"]) != _key(a.id, b.id)
	)


## Every open question from or to any of them.
func _drop_questions(ids: Array) -> void:
	_asked = _asked.filter(
		func(one: Dictionary) -> bool: return one["from"] not in ids and one["to"] not in ids
	)


func _days(rule: String) -> int:
	return roundi(_rules[rule] * MINUTES_PER_DAY)


static func _about(villager: Villager) -> Dictionary:
	return {"id": villager.id, "name": villager.name}


static func _key(a: String, b: String) -> String:
	return "%s %s" % ([a, b] if a < b else [b, a])
