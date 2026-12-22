extends RefCounted
## The age the village lives in (decision 0045, #312). An era is a file in content/eras/. When
## all of its `key_techs` are known, the next one begins at midnight, and that day is a festival:
## nobody works, and everyone comes to the well. A funeral that morning goes first, a storm puts
## it off by a day, and a wedding on that day waits until the next.

const Content := preload("res://content.gd")
const Villager := preload("res://villager.gd")

const FIRST := "medieval"
const MEETING_PLACE := "well"

const MINUTES_PER_DAY := 1440
const STARTS_FROM := 9 * 60
## Later than this, it's put off to the next day.
const STARTS_UNTIL := 12 * 60

static var _eras: Dictionary = {}

var current := FIRST

## Whether a festival is still to come.
var is_due := false
## The tick when the festival is over, or 0 without one.
var festival_until := 0


## Every era in content/eras, by id.
static func all() -> Dictionary:
	if _eras.is_empty():
		for era in Content.load_all("eras"):
			_eras[era["id"]] = era
	return _eras


func label() -> String:
	return all()[current]["label"]


## As `era` for clients.
func describe() -> Dictionary:
	return {"id": current, "label": label()}


func is_festival(world: RefCounted) -> bool:
	return world.tick < festival_until


## Once a tick, after the techs.
func step(world: RefCounted) -> void:
	if festival_until > 0 and world.tick >= festival_until:
		festival_until = 0
	var minute: int = world.calendar.minute_of_day(world.tick)
	if minute == 0:
		_may_turn(world)
	elif is_due and minute >= STARTS_FROM and minute <= STARTS_UNTIL:
		_may_celebrate(world)


func _may_turn(world: RefCounted) -> void:
	var era: Dictionary = all()[current]
	if era["key_techs"].is_empty() or era["next"] == null:
		return
	if not world.techs.knows_all(era["key_techs"]):
		return
	current = era["next"]
	is_due = true
	var line := "The village entered a new age: the %s" % label()
	world.happenings.tell("era", line, [], world)


func _may_celebrate(world: RefCounted) -> void:
	if world.weather.is_storming() or not world.deaths.funeral_of(world).is_empty():
		return
	is_due = false
	festival_until = world.tick + int(all()[current]["festival_minutes"])
	world.courting.put_off_weddings(festival_until, world)


## A minute of free time while everyone celebrates. Returns false without a festival, or if
## there's no way to it.
func spend(villager: Villager, world: RefCounted) -> bool:
	if not is_festival(world) or MEETING_PLACE not in world.entities:
		return false
	return villager.walk_to(MEETING_PLACE, world)


func is_celebrating(villager: Villager, world: RefCounted) -> bool:
	return is_festival(world) and villager.place == MEETING_PLACE and villager.activity == "wander"


func save_state() -> Dictionary:
	return {"current": current, "due": is_due, "until": festival_until}


## Older saves are from before the first change.
func load_state(saved: Dictionary) -> void:
	current = saved.get("current", FIRST)
	is_due = saved.get("due", false)
	festival_until = int(saved.get("until", 0))
