extends RefCounted
## The evening after a funeral (#470, decision 0060): whoever was there goes to the shore, kneels
## down and sets a small boat with a lantern on the water. In a storm they wait for the next
## evening. It's a rule and costs no thought. The app draws the boats and knows where each of them
## is from the minutes alone.

const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const ACTIVITY := "boats"
const FUNERAL := "funeral"
const SHORE := "shell_beach"

const DAY := 1440
## They set off, the first boat goes, and people go home. Placeholders.
const GATHER := 20 * 60 + 15
const FIRST := 20 * 60 + 45
const HOME := 21 * 60 + 40
## The last lantern has gone out so many minutes after the first boat (look/lantern_boats.gd).
const BOATS_OUT := 125
const MINUTES_EACH := 0.6
const MOST := 40
const FROM_THE_EDGE := 1.0

## Who died, who was there, and the tick of the first boat, or -1 before it's certain. {} for none.
var _evening := {}


## Once a tick, before the dead are buried: whoever stands at the grave comes in the evening.
func step(world: RefCounted) -> void:
	for one: Dictionary in world.deaths.funeral_of(world):
		if _evening.get("who") != one["id"]:
			_evening = {"who": one["id"], "name": one["name"], "by": [], "since": -1}
		for villager: Villager in world.entities_of("villager"):
			var is_there := villager.activity == FUNERAL and not villager.is_walking()
			if is_there and villager.id not in _evening["by"] and _evening["by"].size() < MOST:
				_evening["by"].append(villager.id)
	if _evening.is_empty():
		return
	var minute: int = world.calendar.minute_of_day(world.tick)
	if minute == GATHER and _evening["since"] < 0:
		_begin(world)
	elif _evening["since"] >= 0 and world.tick >= _evening["since"] + BOATS_OUT:
		_evening = {}


func _begin(world: RefCounted) -> void:
	_evening["by"] = _evening["by"].filter(
		func(id: String) -> bool:
			var villager := world.entities.get(id) as Villager
			return villager != null and not world.ageing.stays_home(villager)
	)
	if _evening["by"].is_empty() or SHORE not in world.entities:
		_evening = {}
	elif not world.weather.is_storming():
		_evening["since"] = world.tick + FIRST - GATHER
		var line := "They set lantern boats on the water for %s" % _evening["name"]
		world.happenings.tell("lantern_boats", line, _evening["by"], world, {"where": SHORE})


## Whether this evening is for the boats, for somebody who was at the funeral. An order of the
## god's comes first.
func takes(villager: Villager, world: RefCounted) -> bool:
	var is_theirs: bool = (
		_evening.get("since", -1) >= 0
		and villager.id in _evening["by"]
		and world.tick < _evening["since"] + HOME - FIRST
		and not world.weather.is_storming()
	)
	if not is_theirs:
		if villager.activity == ACTIVITY:
			villager.activity = "idle"
		return false
	if villager.activity != ACTIVITY:
		villager.settle(world)
		villager.leave_talk(world)
		villager.task = {}
		villager.reserved = {}
		villager.linger_until = 0
		villager.activity = ACTIVITY
		villager.walk_to(SHORE, world)
	return true


## Whether they set their own boat down in this very minute.
func lets_go(villager: Villager, world: RefCounted) -> bool:
	if villager.activity != ACTIVITY or villager.is_walking() or _evening.get("since", -1) < 0:
		return false
	var number: int = _evening["by"].find(villager.id)
	return world.tick == _evening["since"] + floori(number * MINUTES_EACH)


## As `lantern_boats` in a snapshot, or {} while there are none. The app hears of them from when
## people set off, before the first boat, so everybody kneels at their place in time.
func describe(world: RefCounted) -> Dictionary:
	if _evening.get("since", -1) < 0:
		return {}
	var out: Vector2 = world.entities[SHORE].position.normalized()
	var middle: Vector2 = out * (world.island_radius - FROM_THE_EDGE)
	return {
		"villager_id": _evening["who"],
		"since_tick": _evening["since"],
		"x": middle.x,
		"z": middle.y,
		"by": _evening["by"],
	}


func save_state() -> Dictionary:
	return _evening.duplicate(true)


func load_state(saved: Dictionary) -> void:
	_evening = saved.duplicate(true)
	if not _evening.is_empty():
		_evening["since"] = int(_evening["since"])
