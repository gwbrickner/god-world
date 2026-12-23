extends RefCounted
## Letters to the god (#333, decision 0049). What happens to people gives them a reason to write:
## thanks, something big, a worry, or hurt. In the evening one of them does, the one with the
## strongest reason, and never the same person twice in a row. The words come from the brain
## (postman.gd). Letters wait until he reads them. He can write one line back, which they remember,
## and it moves nothing else. The numbers are `letters` in the config.

signal changed(letter: Dictionary)

const Content := preload("res://content.gd")
const Farming := preload("res://farming.gd")
const Items := preload("res://items.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")
const Wording := preload("res://wording.gd")

const THANKS := "thanks"
const BIG := "big"
const WORRY := "worry"
const HURT := "hurt"

## How strong each reason is.
const WEIGHT := {THANKS: 3, BIG: 3, WORRY: 2, HURT: 2}

## Below so many days of food a gift of food is worth a letter.
const HUNGRY_DAYS := 3.0
const MAX_ABOUT := 160

## All that are kept, the oldest first, as in the `letters` message.
var kept: Array[Dictionary] = []

## {who, why, about, tick}, the oldest first.
var _reasons: Array[Dictionary] = []

## How many days in a row somebody has been very hungry or without a fire, by villager id.
var _bad_days: Dictionary[String, int] = {}
var _count := 0
var _last_writer := ""
var _last_day := -99
var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["letters"]


## Something happened. Only what's in the line is ever told to whoever writes, so they can't thank
## him for something he didn't do.
func hear(world: RefCounted, one: Dictionary, _memory: String, _heard: Dictionary) -> void:
	var ids: Array = one["villager_ids"]
	match one["kind"]:
		"healed", "made":
			_add(ids[0] if not ids.is_empty() else "", THANKS, one["text"], world)
		"god_gift":
			if Farming.days_of_food(world) < HUNGRY_DAYS and _is_food(world.powers.gifts):
				var about := "%s, when there was hardly any food left" % one["text"]
				_add(_hungriest(world), THANKS, about, world)
		"wedding", "first_home":
			_add(ids[0], BIG, one["text"], world)
		"birth":
			var child := world.entities.get(ids[0]) as Villager
			_add(child.parents[0] if not child.parents.is_empty() else "", BIG, one["text"], world)
		"death":
			_add(_closest_to(ids[0], world), BIG, one["text"], world)


## He punished somebody, and there was no reason for it.
func was_hurt(villager: Villager, about: String, world: RefCounted) -> void:
	_add(villager.id, HURT, about, world)


static func _is_food(gifts: Array) -> bool:
	return not gifts.is_empty() and gifts[-1]["item"] in Items.foods()


static func _hungriest(world: RefCounted) -> String:
	var found := ""
	var lowest := INF
	for villager: Villager in world.entities_of("villager"):
		if world.ageing.thinks_freely(villager) and villager.needs.get("hunger", 100.0) < lowest:
			found = villager.id
			lowest = villager.needs.get("hunger", 100.0)
	return found


## The partner of somebody who died, or else a child or parent of theirs.
static func _closest_to(id: String, world: RefCounted) -> String:
	var dead: Dictionary = world.deaths.find(id)
	if dead.get("partner", "") in world.entities:
		return dead["partner"]
	for villager: Villager in world.entities_of("villager"):
		if id in villager.parents or villager.id in dead.get("parents", []):
			return villager.id
	return ""


func _add(who: String, why: String, about: String, world: RefCounted) -> void:
	if not _rules["on"] or not who in world.entities:
		return
	_reasons = _reasons.filter(
		func(one: Dictionary) -> bool: return one["who"] != who or one["why"] != why
	)
	_reasons.append({"who": who, "why": why, "about": about.left(MAX_ABOUT), "tick": world.tick})


## Once a day, at midnight: who has had bad days for a while, and which reasons have faded.
func step(world: RefCounted) -> void:
	if world.calendar.minute_of_day(world.tick) != 0 or world.routine == null:
		return
	var oldest: int = world.tick - int(_rules["fades_after_days"]) * 1440
	_reasons = _reasons.filter(func(one: Dictionary) -> bool: return one["tick"] >= oldest)
	for villager: Villager in world.entities_of("villager"):
		var what := _what_is_bad(villager, world)
		_bad_days[villager.id] = 0 if what.is_empty() else _bad_days.get(villager.id, 0) + 1
		if _bad_days[villager.id] == int(_rules["worry_days"]):
			var name := Wording.name_of(villager, world)
			var about := "%s %s for %d days now" % [name, what, _bad_days[villager.id]]
			_add(villager.id, WORRY, about, world)
	for id: String in _bad_days.keys():
		if id not in world.entities:
			_bad_days.erase(id)


static func _what_is_bad(villager: Villager, world: RefCounted) -> String:
	# Whoever was born this minute has no needs yet.
	if "hunger" in villager.needs and world.routine.is_very_hungry(villager):
		return "has been very hungry"
	var house := world.entities.get(villager.house) as Place
	var today: int = world.calendar.days_elapsed(world.tick)
	if house != null and house.cold_day >= today - 1:
		return "has had no wood for a fire at home"
	return ""


## Who writes tonight and why, or {}.
func pick(world: RefCounted) -> Dictionary:
	var today: int = world.calendar.days_elapsed(world.tick)
	if not _rules["on"] or today - _last_day < int(_rules["days_apart"]):
		return {}
	var best := {}
	for one in _reasons:
		var writer := world.entities.get(one["who"]) as Villager
		if writer == null or one["who"] == _last_writer or writer.age < _rules["from_age"]:
			continue
		if best.is_empty() or WEIGHT[one["why"]] >= WEIGHT[best["why"]]:
			best = one  # the newest of those that are as strong
	return best


## It's written, for one of the reasons from pick().
func write(reason: Dictionary, text: String, world: RefCounted) -> void:
	_reasons.erase(reason)
	_count += 1
	_last_writer = reason["who"]
	_last_day = world.calendar.days_elapsed(world.tick)
	var letter := {
		"id": "letter-%d" % _count,
		"villager_id": reason["who"],
		"name": world.entities[reason["who"]].name,
		"tick": world.tick,
		"why": reason["why"],
		"text": text,
		"is_read": false,
	}
	kept.append(letter)
	if kept.size() > int(_rules["keep"]):
		kept.pop_front()
	changed.emit(letter)


func find(id: String) -> Dictionary:
	for letter in kept:
		if letter["id"] == id:
			return letter
	return {}


func read(id: String) -> void:
	var letter := find(id)
	if not letter.is_empty() and not letter["is_read"]:
		letter["is_read"] = true
		changed.emit(letter)


## One line back, once for each letter.
func answer(id: String, text: String, world: RefCounted) -> void:
	var letter := find(id)
	if letter.is_empty() or "answer" in letter:
		return
	letter["is_read"] = true
	letter["answer"] = text
	var writer := world.entities.get(letter["villager_id"]) as Villager
	if writer != null:
		var line := "The god wrote back to %s: %s" % [Wording.name_of(writer, world), text]
		world.happenings.tell("letter_answer", line, [writer.id], world, {"cause": "god"})
	changed.emit(letter)


func save_state() -> Dictionary:
	return {
		"kept": kept,
		"reasons": _reasons,
		"bad_days": _bad_days,
		"count": _count,
		"last_writer": _last_writer,
		"last_day": _last_day,
	}


func load_state(saved: Dictionary) -> void:
	kept.clear()
	_reasons.clear()
	_bad_days.clear()
	for letter: Dictionary in saved.get("kept", []):
		kept.append(letter.merged({"tick": int(letter["tick"])}, true))
	for one: Dictionary in saved.get("reasons", []):
		_reasons.append(one.merged({"tick": int(one["tick"])}, true))
	for id: String in saved.get("bad_days", {}):
		_bad_days[id] = int(saved["bad_days"][id])
	_count = int(saved.get("count", 0))
	_last_writer = saved.get("last_writer", "")
	_last_day = int(saved.get("last_day", -99))
