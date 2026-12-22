extends RefCounted
## What someone does in their free time at about the same hour on most days becomes a habit
## (decision 0046, #320): they do it without planning it, until they haven't for a week. The
## numbers are `habits` in the config, and `on` turns them off.
##
## Villager.pastimes has what they did lately, as [goal id, target, day, minute of the day], and
## Villager.habits what became of it: {id, target, minute, last_day}.

const Gathering := preload("res://gathering.gd")
const Villager := preload("res://villager.gd")
const Wording := preload("res://wording.gd")

## How long before its usual time they set off, in minutes.
const EARLY := 20

const TEXTS := {
	"go_to": "goes to %s %s",
	"talk_to": "goes to see %s %s",
	"gather": "gathers at %s %s",
}

## Until this minute of the day, it's called that.
const TIMES := [
	[8 * 60, "early in the morning"],
	[11 * 60 + 30, "in the morning"],
	[13 * 60 + 30, "around noon"],
	[17 * 60, "in the afternoon"],
	[19 * 60, "after work"],
	[24 * 60, "at dusk"],
]

var is_on := true

var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["habits"]
	is_on = _rules["on"]


## Once a tick. In the morning, habits they've dropped end.
func step(world: RefCounted) -> void:
	if world.routine == null or not world.routine.is_waking_time(world):
		return
	var oldest: int = world.calendar.days_elapsed(world.tick) - int(_rules["ends_after_days"])
	for villager: Villager in world.entities_of("villager"):
		villager.habits = villager.habits.filter(
			func(habit: Dictionary) -> bool:
				return is_on and habit["last_day"] >= oldest and habit["target"] in world.entities
		)


## They did this just now. Counts once a day.
func note(villager: Villager, id: String, target: Variant, world: RefCounted) -> void:
	if not is_on or id not in TEXTS or target == null:
		return
	var today: int = world.calendar.days_elapsed(world.tick)
	var minute: int = world.calendar.minute_of_day(world.tick)
	var is_same := func(row: Array) -> bool: return row[0] == id and row[1] == target
	if villager.pastimes.any(
		func(row: Array) -> bool: return is_same.call(row) and row[2] == today
	):
		return
	villager.pastimes = villager.pastimes.filter(
		func(row: Array) -> bool: return row[2] > today - int(_rules["days"])
	)
	villager.pastimes.append([id, target, today, minute])
	var about_then := villager.pastimes.filter(
		func(row: Array) -> bool:
			return is_same.call(row) and absi(row[3] - minute) <= _rules["minutes_around"]
	)
	for habit: Dictionary in villager.habits:
		if habit["id"] == id and habit["target"] == target:
			if absi(habit["minute"] - minute) <= _rules["minutes_around"]:
				habit["last_day"] = today
			return
	if about_then.size() >= _rules["times"] and villager.habits.size() < _rules["most"]:
		villager.habits.append({"id": id, "target": target, "minute": minute, "last_day": today})


## Whether they have this habit, at a time from `from` up to `until`.
func has(villager: Villager, id: String, target: String, from: int, until: int) -> bool:
	return villager.habits.any(
		func(habit: Dictionary) -> bool:
			return (
				habit["id"] == id
				and habit["target"] == target
				and habit["minute"] >= from
				and habit["minute"] < until
			)
	)


## For someone with nothing planned: makes a habit whose time it is their goal. Returns false if
## there's none.
func begin(villager: Villager, world: RefCounted) -> bool:
	if not is_on:
		return false
	var today: int = world.calendar.days_elapsed(world.tick)
	var minute: int = world.calendar.minute_of_day(world.tick)
	for habit: Dictionary in villager.habits:
		var is_due: bool = (
			minute >= habit["minute"] - EARLY
			and minute <= habit["minute"] + _rules["minutes_around"]
		)
		if habit["last_day"] == today or not is_due or habit.get("tried_day", -1) == today:
			continue
		habit["tried_day"] = today
		if not _is_possible(habit, world):
			continue
		villager.goals = [
			{"id": habit["id"], "target": habit["target"], "is_reached": false, "is_habit": true}
		]
		return true
	return false


static func _is_possible(habit: Dictionary, world: RefCounted) -> bool:
	if habit["target"] not in world.entities:
		return false
	if habit["id"] != Gathering.GATHER:
		return true
	return Gathering.problem_with(world.entities[habit["target"]], world).is_empty()


## For the panel and the brain, like "goes to the well at dusk".
static func texts(villager: Villager, world: RefCounted) -> Array:
	return villager.habits.map(
		func(habit: Dictionary) -> String:
			var time := ""
			for row: Array in TIMES:
				if habit["minute"] < row[0]:
					time = row[1]
					break
			return TEXTS[habit["id"]] % [Wording.target(habit["target"], world), time]
	)
