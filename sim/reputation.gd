extends RefCounted
## What a family is known for (decision 0046, #338): generous or grasping, hard-working or idle,
## peaceful or quarrelsome, each from -1 to 1. Every morning each score moves a little toward
## how the last day went, so it takes years to earn and about a generation to fade. Strangers
## start out a little better or worse with each other for it. The numbers are `reputation` in
## the config, and `on` turns it off.

const Ageing := preload("res://ageing.gd")
const Families := preload("res://families.gd")
const Farming := preload("res://farming.gd")
const Villager := preload("res://villager.gd")

## A gift counts like this many baskets brought in.
const GIFT := 10

const GENEROUS := "generous"
const HARD_WORKING := "hard-working"
const PEACEFUL := "peaceful"

## The word for a high score, and the one for a low one.
const WORDS := {
	GENEROUS: ["generous", "grasping"],
	HARD_WORKING: ["hard-working", "idle"],
	PEACEFUL: ["peaceful", "quarrelsome"],
}

## Working this many minutes more or less than the village does on average is all one can do.
const WORK_RANGE := 120.0

## A tense talk is remembered more than a warm one.
const TENSE_WEIGHT := 2.0

## With food for fewer days than this, the village is short of it.
const SHORT_OF_FOOD := 3.0

## Scores go in steps this small, so that a save has them exactly.
const STEP := 1.0 / 65536.0

const MINUTES_PER_HOUR := 60

const NOTHING_YET := {"brought": 0, "ate": 0, "cared": 0, "talks": 0, "warm": 0, "tense": 0}

var is_on := true

## Family -> what it's known for -> score.
var scores: Dictionary = {}

var _rules: Dictionary
var _today: Dictionary = {}  # family -> as in NOTHING_YET


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["reputation"]
	is_on = _rules["on"]


## Whose name someone's deeds count for: their own family, or their partner's when they live in
## that family's house.
static func counts_for(villager: Villager, world: RefCounted) -> String:
	var partner := world.entities.get(world.relationships.partner_of(villager.id)) as Villager
	if partner == null or partner.family == villager.family or partner.house != villager.house:
		return villager.family
	var house: RefCounted = world.entities.get(villager.house)
	var is_theirs: bool = (
		house != null and house.label.to_lower().begins_with("%s " % partner.family)
	)
	return partner.family if is_theirs else villager.family


## Once a tick, before the day's hours of work are forgotten (see tiredness.gd).
func step(world: RefCounted) -> void:
	if not is_on or world.routine == null:
		return
	if world.tick % MINUTES_PER_HOUR == 0:
		for villager: Villager in world.entities_of("villager"):
			_note_care(villager, world)
	if world.routine.is_waking_time(world):
		_end_day(world)


func _note_care(villager: Villager, world: RefCounted) -> void:
	if villager.order.get("id") != Ageing.CARE_FOR or villager.is_walking():
		return
	var patient := world.entities.get(villager.order["target"]) as Villager
	if patient != null and counts_for(patient, world) != counts_for(villager, world):
		_count(villager, "cared", 1, world)


func brought_food(villager: Villager, count: int, world: RefCounted) -> void:
	_count(villager, "brought", count, world)


## They gave something of their own to people who have less.
func gave(villager: Villager, world: RefCounted) -> void:
	_count(villager, "brought", GIFT, world)


## Only what those eat who could work for it: children, the old and the sick don't make a family
## look bad.
func ate(villager: Villager, world: RefCounted) -> void:
	if world.routine != null and world.routine.work.is_worker(villager) and not villager.is_unwell:
		_count(villager, "ate", 1, world)


## Two villagers talked, and got along like this.
func talked(a: Villager, b: Villager, tone: String, world: RefCounted) -> void:
	if counts_for(a, world) == counts_for(b, world):
		return
	for villager: Villager in [a, b]:
		_count(villager, "talks", 1, world)
		if tone in ["warm", "tense"]:
			_count(villager, tone, 1, world)


func _count(villager: Villager, what: String, by: int, world: RefCounted) -> void:
	if not is_on or villager.family.is_empty() or by == 0:
		return
	var day: Dictionary = _today.get_or_add(counts_for(villager, world), NOTHING_YET.duplicate())
	day[what] += by


func _end_day(world: RefCounted) -> void:
	var hours := {}  # family -> [minutes worked, workers]
	var everyone := [0, 0]
	var families := {}
	for villager: Villager in world.entities_of("villager"):
		var family := counts_for(villager, world)
		families[family] = true
		if not world.routine.work.is_worker(villager) or villager.is_unwell:
			continue
		var worked: Array = hours.get_or_add(family, [0, 0])
		for sum: Array in [worked, everyone]:
			sum[0] += villager.minutes_worked
			sum[1] += 1
	var is_short: bool = Farming.days_of_food(world) < SHORT_OF_FOOD
	for family: String in families:
		if family.is_empty():
			continue
		var day: Dictionary = _today.get(family, NOTHING_YET)
		var worked: Array = hours.get(family, [0, 0])
		var more := 0.0
		if worked[1] > 0:
			more = worked[0] / float(worked[1]) - everyone[0] / float(everyone[1])
		var marks := {
			GENEROUS: _mark_for_giving(day, is_short),
			HARD_WORKING: more / WORK_RANGE,
			PEACEFUL: (day["warm"] - TENSE_WEIGHT * day["tense"]) / maxf(day["talks"], 1.0),
		}
		var known: Dictionary = scores.get_or_add(family, {})
		for what: String in marks:
			var score: float = known.get(what, 0.0)
			var mark := clampf(marks[what], -1.0, 1.0)
			known[what] = snappedf(score + (mark - score) * _rules["change_per_day"], STEP)
	_today.clear()
	world.relationships.first_impressions = _impressions()


## Food brought in against food eaten is worth half, and eating more only looks grasping while
## the village is short of food. Looking after a neighbor is worth it all.
static func _mark_for_giving(day: Dictionary, is_short: bool) -> float:
	var food := 0.0
	if day["ate"] + day["brought"] > 0:
		food = (day["brought"] - day["ate"]) / float(day["ate"] + day["brought"])
	if not is_short:
		food = maxf(food, 0.0)
	return 0.5 * food + float(day["cared"] > 0)


## Family -> what being from it adds to how a stranger feels.
func _impressions() -> Dictionary:
	var found := {}
	for family: String in scores:
		var sum := 0.0
		for what: String in scores[family]:
			sum += scores[family][what]
		found[family] = _rules["first_impression"] * sum / WORDS.size()
	return found


## Like "the generous, hard-working Fenns", or "" for a family that isn't known for anything.
func text(villager: Villager, world: RefCounted) -> String:
	var family := counts_for(villager, world)
	var words := []
	for what: String in WORDS:
		var score: float = scores.get(family, {}).get(what, 0.0)
		if absf(score) >= _rules["known_from"]:
			words.append(WORDS[what][0 if score > 0.0 else 1])
	if words.is_empty() or not is_on:
		return ""
	return "the %s %s" % [", ".join(words), Families.plural(family)]


func save_state() -> Dictionary:
	return {"scores": scores.duplicate(true), "today": _today.duplicate(true)}


func load_state(saved: Dictionary, world: RefCounted) -> void:
	scores = saved.get("scores", {}).duplicate(true)
	_today.clear()
	for family: String in saved.get("today", {}):
		_today[family] = NOTHING_YET.duplicate()
		for what: String in saved["today"][family]:
			_today[family][what] = int(saved["today"][family][what])
	world.relationships.first_impressions = _impressions() if is_on else {}
