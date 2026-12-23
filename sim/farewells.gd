extends RefCounted
## How somebody old dies (#533, decision 0064). When it's certain that they won't recover, they have
## until the coming evening. Then they get up once more, walk to the well or in front of their own
## door, sit down, and fall asleep for good. The app shows a small light that goes up from them. The
## god can still heal them until they've sat down.

const Deaths := preload("res://deaths.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const FAREWELL := "farewell"
const WELL := Deaths.MEETING_PLACE
const CARE := "care_for"
const DAY := 1440

## Placeholders. They die in this hour of the evening, at least so many minutes apart, and set off
## so many minutes before.
const FROM := 19 * 60 + 30
const UNTIL := 20 * 60 + 30
const APART := 20
const COMES_EARLY := 15
## Farther than this is too far for them, in metres, and then it's their own door.
const FAR := 50.0
const IN_FRONT := 1.0
## Only below so many degrees do they stay in bed. An evening over the snow is worth it.
const TOO_COLD := 0

## {id, at_tick, place}, the next one first. `place` is null until they set off, and "" for whoever
## stays in bed.
var _all: Array[Dictionary] = []


## They won't recover: from now on their time is set.
func begin(villager: Villager, world: RefCounted) -> void:
	if not has(villager.id):
		_all.append({"id": villager.id, "at_tick": _find_time(villager, world), "place": null})
		_all.sort_custom(
			func(a: Dictionary, b: Dictionary) -> bool: return a["at_tick"] < b["at_tick"]
		)
		world.requests.close_help(villager.id, world.requests.CARE)
		_let_carers_go(villager.id, world)


## Nobody has to stay at their bedside any more.
static func _let_carers_go(id: String, world: RefCounted) -> void:
	for other: Villager in world.entities_of("villager"):
		if other.order.get("id") == CARE and other.order["target"] == id:
			other.order = {}
			other.activity = "idle"


func has(id: String) -> bool:
	return _all.any(func(one: Dictionary) -> bool: return one["id"] == id)


## The coming evening on which there's room for one more.
func _find_time(villager: Villager, world: RefCounted) -> int:
	var midnight: int = world.tick - world.calendar.minute_of_day(world.tick)
	if world.tick + COMES_EARLY > midnight + FROM:
		midnight += DAY
	var luck: float = world.ageing.roll(villager.id, "farewell", world)
	while true:
		for i in (UNTIL - FROM) / APART + 1:
			# The first try is anywhere in the hour, and then one after the other.
			var minute := roundi(luck * (UNTIL - FROM)) if i == 0 else (i - 1) * APART
			var at := midnight + FROM + minute
			if _all.all(func(one: Dictionary) -> bool: return absi(one["at_tick"] - at) >= APART):
				return at
		midnight += DAY
	return 0


## Once a tick, before the dead are counted.
func step(world: RefCounted) -> void:
	for one in _all.duplicate():
		var villager := world.entities.get(one["id"]) as Villager
		if villager == null or villager.ill_until == 0:
			_all.erase(one)  # healed, or they died of something else
			continue
		if one["place"] == null and world.tick >= one["at_tick"] - COMES_EARLY:
			one["place"] = _where(villager, world)
		if world.tick >= one["at_tick"]:
			villager.is_dying = true
			_all.erase(one)


## In a storm, in frost and at a festival they stay in bed.
static func _where(villager: Villager, world: RefCounted) -> String:
	if (
		world.weather.is_storming()
		or world.weather.is_on and world.weather.temperature(world) < TOO_COLD
		or world.eras.is_festival(world)
		or villager.is_starving
	):
		return ""
	var well := world.entities.get(WELL) as Place
	if well != null and villager.position.distance_to(well.position) <= FAR:
		return WELL
	return villager.house if villager.house in world.entities else ""


## Whether it's their last quarter of an hour, and they aren't in bed any more.
func takes(villager: Villager, world: RefCounted) -> bool:
	var place := ""
	for one in _all:
		if one["id"] == villager.id and one["place"] != null:
			place = one["place"]
	if place.is_empty():
		return false
	if villager.activity != FAREWELL:
		villager.settle(world)
		villager.leave_talk(world)
		villager.task = {}
		villager.reserved = {}
		world.stores.leave_everything(villager, world, true)
		villager.activity = FAREWELL
		if place == WELL:
			villager.walk_to(WELL, world)
		else:
			var house: Place = world.entities[place]
			villager.walk_beside(house.position, house.radius + IN_FRONT, world)
	return true


## Whether they've sat down. From then on nobody can hold them back.
func is_final(villager: Villager) -> bool:
	return villager.activity == FAREWELL and not villager.is_walking()


## As `farewell` in a snapshot, or {}.
func describe(_world: RefCounted) -> Dictionary:
	for one in _all:
		if one["place"] != null:
			var said := {"villager_id": one["id"], "at_tick": one["at_tick"]}
			said["is_inside"] = one["place"].is_empty()
			if not one["place"].is_empty():
				said["place"] = one["place"]
			return said
	return {}


func save_state() -> Array:
	return _all.duplicate(true)


func load_state(saved: Array) -> void:
	_all.clear()
	for row: Dictionary in saved:
		row["at_tick"] = int(row["at_tick"])
		_all.append(row)
