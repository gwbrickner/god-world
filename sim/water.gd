extends RefCounted
## Water (#350, decision 0046). The wells share the island's groundwater: rain fills it, and
## everyone's use and dry days lower it. Every household fetches water once a day, which takes no
## time when a well is near. When the wells run low, it's a walk to the spring at the shore, and
## a home that got none works a little slower the next day. Nobody dies of thirst. The numbers
## are `water` in the config.

const Ageing := preload("res://ageing.gd")
const Construction := preload("res://construction.gd")
const Light := preload("res://light.gd")
const Place := preload("res://place.gd")
const Starts := preload("res://starts.gd")
const Villager := preload("res://villager.gd")

const WELL := "well"
const DUG_WELL := "dug_well"

## A simple one that shipwrecked people dig first (#385), beside their campfire.
const WATERHOLE := "waterhole"
const TECH := "wells"

## Fresh water comes out of the rocks there, whatever the weather.
const SPRING := "fishing_spot"

const NATURE := "nature"
const MINUTES_PER_HOUR := 60
const FETCH_FROM := 16 * 60
const FETCH_UNTIL := 21 * 60

## Goes in steps this small, so that a save has it exactly.
const STEP := 1.0 / 65536.0

var is_on := true
var level := 1.0
var is_low := false

## Today: house id -> the villager who fetches its water, or "" once it's there.
var fetching: Dictionary = {}

var _dry_homes: Dictionary = {}  # house id -> the day it has no water
var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["water"]
	is_on = _rules["on"]
	level = _rules["start"]


static func wells(world: RefCounted) -> Array:
	return world.entities_of("place").filter(
		func(place: Place) -> bool:
			var is_first: bool = place.id == WELL and not Starts.has_other_name(world.start, WELL)
			return is_first or place.building in [DUG_WELL, WATERHOLE] and place.is_built()
	)


func step(world: RefCounted) -> void:
	if not is_on or world.routine == null:
		return
	if world.tick % MINUTES_PER_HOUR == 0 and world.weather.is_raining():
		_change(_rules["per_rain_hour"], world)
	var minute: int = world.calendar.minute_of_day(world.tick)
	if minute == 0:
		_end_day(world)
	elif minute == FETCH_FROM:
		_send_someone(world)
	elif minute > FETCH_FROM and minute < FETCH_UNTIL and not fetching.is_empty():
		_look_who_is_there(world)


func _change(by: float, world: RefCounted) -> void:
	level = clampf(snappedf(level + by, STEP), 0.0, 1.0)
	if not is_low and level < _rules["low_below"]:
		is_low = true
		var line := "The wells run low, and people fetch water at the shore"
		world.happenings.tell("wells_low", line, [], world, {"cause": NATURE})
	elif is_low and level >= _rules["full_again"]:
		is_low = false
		world.happenings.tell(
			"wells_full", "There's enough water in the wells again", [], world, {"cause": NATURE}
		)


## Everyone used some. More wells take it from more ground, so each day costs less.
func _end_day(world: RefCounted) -> void:
	var people: int = world.entities_of("villager").size()
	var used: float = people * _rules["per_person_day"] / maxi(wells(world).size(), 1)
	if not world.weather.rained_yesterday():
		used += _rules["dry_day"]
	_change(-used, world)
	var today: int = world.calendar.days_elapsed(world.tick)
	_dry_homes.clear()
	for house: String in fetching:
		if fetching[house] != "":
			_dry_homes[house] = today
	fetching.clear()


## One adult for each home that's too far from water to have it at hand.
func _send_someone(world: RefCounted) -> void:
	fetching.clear()
	for house: Place in Light.homes(world):
		var source := source_for(house.position, world)
		if source == null or source.position.distance_to(house.position) <= _rules["near"]:
			continue
		var best: Villager = null
		var lowest := INF
		for villager: Villager in world.entities_of("villager"):
			if villager.house != house.id or world.ageing.stays_home(villager):
				continue
			if not world.ageing.thinks_freely(villager):
				continue
			var today: int = world.calendar.days_elapsed(world.tick)
			var turn := Ageing.roll(villager.id, "water %d" % today, world)
			if turn < lowest:
				best = villager
				lowest = turn
		if best != null:
			fetching[house.id] = best.id


## The nearest well, or the spring when they run low.
func source_for(spot: Vector2, world: RefCounted) -> Place:
	if is_low:
		return world.entities.get(SPRING) as Place
	var best: Place = null
	for well: Place in wells(world):
		if best == null or well.position.distance_to(spot) < best.position.distance_to(spot):
			best = well
	return world.entities.get(SPRING) as Place if best == null else best


func _look_who_is_there(world: RefCounted) -> void:
	for house: String in fetching:
		var villager := world.entities.get(fetching[house]) as Villager
		if villager == null or villager.is_walking():
			continue
		var source := source_for(world.entities[house].position, world)
		if source != null and villager.place == source.id:
			fetching[house] = ""


## A minute of free time for whoever fetches the water today. Returns false for anyone else, and
## once it's too late to count.
func spend(villager: Villager, world: RefCounted) -> bool:
	var minute: int = world.calendar.minute_of_day(world.tick)
	if minute < FETCH_FROM or minute >= FETCH_UNTIL:
		return false
	if fetching.get(villager.house, "") != villager.id:
		return false
	var source := source_for(world.entities[villager.house].position, world)
	return source != null and villager.walk_to(source.id, world)


## How fast they work, as a share of the usual.
func pace_of(villager: Villager, world: RefCounted) -> float:
	if _dry_homes.is_empty():
		return 1.0
	var is_dry: bool = _dry_homes.get(villager.house, -1) == world.calendar.days_elapsed(world.tick)
	return _rules["no_water_pace"] if is_dry else 1.0


## Whether the village should dig another well: it knows how, and there are many people for each
## one, or a home is far from all of them and a new one would help it.
func wants_waterhole(world: RefCounted) -> bool:
	var is_coming: bool = world.entities_of("place").any(
		func(place: Place) -> bool: return place.building == WATERHOLE
	)
	return is_on and not is_coming and wells(world).is_empty()


func wants_well(world: RefCounted) -> bool:
	if not is_on or TECH not in world.techs.known:
		return false
	var there := wells(world)
	var is_coming: bool = world.entities_of("place").any(
		func(place: Place) -> bool: return place.building == DUG_WELL and not place.is_built()
	)
	if is_coming:
		return false
	var people: int = world.entities_of("villager").size()
	return people > there.size() * _rules["people_per_well"] or _far_home(world) != null


## The first home that's far from every well and has room for one close enough, or null. Without
## room, a well would land somewhere else and the home would want the next one, without end.
func _far_home(world: RefCounted) -> Place:
	for house: Place in Light.homes(world):
		var is_near := wells(world).any(
			func(well: Place) -> bool:
				return well.position.distance_to(house.position) <= _rules["far"]
		)
		if is_near:
			continue
		var spot := Construction.find_site(DUG_WELL, house, world)
		if spot != Vector2.INF and spot.distance_to(house.position) <= _rules["far"]:
			return house
	return null


## Where the next one goes: by a home that's far from water, or else by the last house.
func where_next(world: RefCounted) -> Place:
	var far := _far_home(world)
	if far != null:
		return far
	var homes: Array = Light.homes(world)
	return null if homes.is_empty() else homes[-1]


func describe() -> Dictionary:
	return {"level": snappedf(level, 0.01), "low": is_low}


func save_state() -> Dictionary:
	return {
		"level": level,
		"low": is_low,
		"fetching": fetching.duplicate(),
		"dry": _dry_homes.duplicate()
	}


func load_state(saved: Dictionary) -> void:
	level = saved.get("level", _rules["start"])
	is_low = saved.get("low", false)
	fetching = saved.get("fetching", {}).duplicate()
	_dry_homes.clear()
	for house: String in saved.get("dry", {}):
		_dry_homes[house] = int(saved["dry"][house])
