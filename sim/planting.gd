extends RefCounted
## People plant trees (#351). When a wood has fewer trees than they should leave standing, whoever
## cuts wood or gathers goes there in their free time and plants one, once a day and not in winter.
## A young tree takes its time. Then the wood gets that much bigger, and gives more each day, up to
## a limit. So it helps next year, and not now. The numbers are `overuse` in the config.

const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")
const WildPlanting := preload("res://wild_planting.gd")

const WOOD := "wood"
const WINTER := 4
const JOBS := ["woodcutter", "gatherer"]

## How big each wood was before anyone planted there, by id.
## So many come up when somebody plants.
const SEEDLINGS := 3
const TREES := "tree"

var _at_first: Dictionary[String, float] = {}

## The young trees: `place`, and the `day` they were planted.
var _young: Array[Dictionary] = []

## Who is at it: minutes so far, and the last day somebody planted, by villager id.
var _minutes: Dictionary[String, int] = {}
var _last_day: Dictionary[String, int] = {}
var _told_season := -1
var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["overuse"]


## Once a day, at midnight: young trees that are big enough now belong to the wood.
func step(world: RefCounted) -> void:
	if world.calendar.minute_of_day(world.tick) != 0:
		return
	var today: int = world.calendar.days_elapsed(world.tick)
	var grown := _young.filter(
		func(tree: Dictionary) -> bool: return today - tree["day"] >= int(_rules["plant_days"])
	)
	for tree: Dictionary in grown:
		_young.erase(tree)
		var wood := world.entities.get(tree["place"]) as Place
		if wood != null and not wood.wild.is_empty():
			WildPlanting.grow_up(world.wilds.forest, "%d %d" % [today, grown.find(tree)], world)


## A minute of free time. Returns false if there's nothing to plant for them.
func spend(villager: Villager, world: RefCounted) -> bool:
	var wood := _where(villager, world)
	if wood == null:
		_minutes.erase(villager.id)
		return false
	if villager.place != wood.id or villager.is_walking():
		return villager.walk_to(wood.id, world)
	_minutes[villager.id] = _minutes.get(villager.id, 0) + 1
	if _minutes[villager.id] >= int(_rules["plant_minutes"]):
		_plant(villager, wood, world)
	return true


## The nearest wood that needs trees, or null.
func _where(villager: Villager, world: RefCounted) -> Place:
	var today: int = world.calendar.days_elapsed(world.tick)
	if (
		not world.overuse.is_on
		or villager.job not in JOBS
		or not villager.carrying.is_empty()
		or _last_day.get(villager.id, -1) == today
		or world.calendar.season(world.tick) == WINTER
		or world.weather.is_storming()
	):
		return null
	var woods: Array = world.entities_of("place").filter(_needs_trees.bind(world))
	return Place.nearest(woods, villager, world)


func _needs_trees(place: Place, world: RefCounted) -> bool:
	if not place.wild.is_empty() and place.wild != TREES:
		return false
	if place.wild == TREES:
		return WildPlanting.is_thin(world)
	if place.resource.get("item") != WOOD or "amount" not in place.resource:
		return false
	var size: float = place.resource["amount"]
	if place.left / size >= _rules["avoid_below"]:
		return false
	var coming := _young.filter(func(tree: Dictionary) -> bool: return tree["place"] == place.id)
	var most: float = _at_first.get(place.id, size) * _rules["plant_most"]
	return size + coming.size() * _rules["plant_wood"] < most


func _plant(villager: Villager, wood: Place, world: RefCounted) -> void:
	var today: int = world.calendar.days_elapsed(world.tick)
	_minutes.erase(villager.id)
	_last_day[villager.id] = today
	if wood.wild.is_empty():
		_at_first.get_or_add(wood.id, wood.resource["amount"])
		_young.append({"place": wood.id, "day": today})
	else:
		WildPlanting.plant(villager.position, SEEDLINGS, world)
	tell(villager, wood, world)


## Once a season, for the news.
func tell(villager: Villager, wood: Place, world: RefCounted) -> void:
	var line := "%s planted young trees in the %s"
	if wood.wild.is_empty():
		line += ". They'll be big next year"
	var season: int = world.calendar.seasons_elapsed(world.tick)
	if season == _told_season:
		return
	_told_season = season
	var name := villager.name.get_slice(" ", 0)
	var where := wood.label.to_lower().trim_prefix("the ")
	world.happenings.tell("planted", line % [name, where], [villager.id], world, {"where": wood.id})


## The young trees of a forest that's only a part of another one now (old_forests.gd).
func move_to(from: String, to: String) -> void:
	_at_first.erase(from)
	for tree: Dictionary in _young:
		if tree["place"] == from:
			tree["place"] = to


## Nobody plants for someone who's gone.
func forget(id: String) -> void:
	_minutes.erase(id)
	_last_day.erase(id)


func save_state() -> Dictionary:
	return {
		"at_first": _at_first,
		"young": _young,
		"minutes": _minutes,
		"last_day": _last_day,
		"told": _told_season,
	}


func load_state(saved: Dictionary) -> void:
	_at_first.clear()
	_young.clear()
	_minutes.clear()
	_last_day.clear()
	for id: String in saved.get("at_first", {}):
		_at_first[id] = float(saved["at_first"][id])
	for tree: Dictionary in saved.get("young", []):
		_young.append({"place": tree["place"], "day": int(tree["day"])})
	for id: String in saved.get("minutes", {}):
		_minutes[id] = int(saved["minutes"][id])
	for id: String in saved.get("last_day", {}):
		_last_day[id] = int(saved["last_day"][id])
	_told_season = int(saved.get("told", -1))
