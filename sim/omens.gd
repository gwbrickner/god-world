extends RefCounted
## Lights in the sky, and dreams (#329, decision 0048). Everyone who's awake and outside sees an
## omen once, and what they make of it follows from who they are. A dream waits until someone
## sleeps, is there when they plan their day that night, and is a memory in the morning. It's
## never an order. Only rules: neither costs a thought.

const Looks := preload("res://looks.gd")
const Villager := preload("res://villager.gd")

const GOD := "god"
const SLEEP := "sleep"
const MINUTES_PER_HOUR := 60
const MINUTES_PER_DAY := 1440

## From here on someone has a lot of it, and below LITTLE they hardly have any. Placeholders.
const A_LOT := 0.6
const LITTLE := 0.3

const WARNING := "warning"
const SIGN := "sign"

const WORDS := {
	WARNING: "%s saw lights in the sky and is sure they were a warning",
	SIGN: "%s saw lights in the sky and takes them for a good sign from the god",
	"wonder": "%s saw lights in the sky and would love to know what makes them",
	"fright": "%s saw lights in the sky and was frightened by them",
	"puzzle": "%s saw lights in the sky and can't say what they meant",
}

const NONE := -1

var from_tick := NONE
var until_tick := NONE

var _is_told := false
var _seen: Array = []  # ids of those who saw this one


func is_there(world: RefCounted) -> bool:
	return from_tick != NONE and world.tick >= from_tick and world.tick < until_tick


func is_planned() -> bool:
	return from_tick != NONE


## At this hour, the next time it is, or right away without one.
func plan(hour: int, minutes: int, world: RefCounted) -> void:
	from_tick = world.tick
	if hour != NONE:
		var now: int = world.calendar.minute_of_day(world.tick)
		from_tick += posmod(hour * MINUTES_PER_HOUR - now, MINUTES_PER_DAY)
	until_tick = from_tick + minutes
	_is_told = false
	_seen.clear()


func step(world: RefCounted) -> void:
	if from_tick == NONE or world.tick < from_tick:
		return
	if world.tick >= until_tick:
		from_tick = NONE
		until_tick = NONE
		_seen.clear()
		return
	if not _is_told:
		_is_told = true
		world.happenings.tell("omen", "Lights moved across the sky", [], world, {"cause": GOD})
	for villager: Villager in world.entities_of("villager"):
		if villager.id in _seen or villager.activity == SLEEP or Looks.is_inside(villager, world):
			continue
		_seen.append(villager.id)
		_make_something_of_it(villager, world)


static func _make_something_of_it(villager: Villager, world: RefCounted) -> void:
	var reading := reading_of(villager)
	if reading == SIGN:
		world.powers.thank(villager, "omen", world)
	var line: String = WORDS[reading] % villager.name.get_slice(" ", 0)
	world.happenings.tell("omen_seen", line, [villager.id], world, {"cause": GOD})


## What they take it for. Fear is the loudest.
static func reading_of(villager: Villager) -> String:
	if villager.fear >= A_LOT:
		return WARNING
	if villager.trust >= A_LOT:
		return SIGN
	if villager.traits.get("curious", 0.0) >= A_LOT:
		return "wonder"
	return "fright" if villager.traits.get("brave", 1.0) < LITTLE else "puzzle"


## The ids of those who are asleep right now and dreaming what he sent.
static func dreaming(world: RefCounted) -> Array:
	var ids := []
	for villager: Villager in world.entities_of("villager"):
		if not villager.dream.is_empty() and villager.activity == SLEEP:
			ids.append(villager.id)
	return ids


## They're up: a dream they had is something to remember, and to talk about.
func on_day_started(world: RefCounted, villager: Villager) -> void:
	if villager.dream.is_empty():
		return
	var line := "%s dreamed: %s" % [villager.name.get_slice(" ", 0), villager.dream]
	villager.dream = ""
	world.happenings.tell("dream", line, [villager.id], world, {"cause": GOD})


func save_state() -> Dictionary:
	return {"from": from_tick, "until": until_tick, "told": _is_told, "seen": _seen.duplicate()}


func load_state(saved: Dictionary) -> void:
	from_tick = int(saved.get("from", NONE))
	until_tick = int(saved.get("until", NONE))
	_is_told = saved.get("told", false)
	_seen = saved.get("seen", []).duplicate()
