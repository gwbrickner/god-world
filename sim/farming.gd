extends RefCounted
## Fields, and the farmers who work them (decision 0042). They're planted in spring, tended a
## little every day of summer and harvested in autumn, and in winter nothing grows. The
## numbers are `farming` in the config. `harvest` alone says how much a field can give, so
## that a tech can raise it later.
##
## A field is a building whose place `grows` an item. How its crop is doing is in Place.crop:
## `state`, `minutes` of planting or of tending today, `tended` days, and `left` to harvest.

const BuildingEffects := preload("res://building_effects.gd")
const Calendar := preload("res://calendar.gd")
const Items := preload("res://items.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const FARM := "farm"

const EMPTY := "empty"
const PLANTED := "planted"
const GROWING := "growing"
const RIPE := "ripe"

## Where food from a field comes from, see diet.gd.
const CROPS := "crops"

const SPRING := 1
const SUMMER := 2
const AUTUMN := 3
const WINTER := 4

const DAYS_PER_SUMMER := Calendar.DAYS_PER_SEASON
const MINUTES_PER_HOUR := 60

const FIELDS_PER_FARMER := 3

## More seed than there are fields.
const ENOUGH := -1

## What the weather does adds up in steps this small, so that a save has it exactly.
const WEATHER_STEP := 1.0 / 1024.0

## They plant while there's food for less than this many times `food_days`: with 20 days, for less
## than 45, a bit more than a year. A placeholder.
const CROPS_AHEAD := 2.25

## A field can only be planted in spring. They start one from so many days before it until so many
## days before its end, and else it would lie bare for most of a year (#729).
const STARTS_BEFORE := 5
const STARTS_UNTIL := 3

const NOTHING_YET := {"state": EMPTY, "minutes": 0.0, "tended": 0, "left": 0, "weather": 0.0}

## How many fields there's seed for this spring, or ENOUGH.
var fields_with_seed := ENOUGH

var _rules: Dictionary
var _seed_rules: Dictionary

## This autumn: how many fields were ripe, what they give in a normal year, and what came in.
var _ripe := 0
var _normal := 0
var _harvested := 0
var _bad_years := 0

## Whether they plant another field, as of that tick. Not saved.
var _wants_more := false
var _counted_tick := -1


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["farming"]
	_seed_rules = config["seed"]


static func fields(world: RefCounted) -> Array:
	return world.entities_of("place").filter(
		func(place: Place) -> bool: return not place.grows.is_empty() and place.is_built()
	)


## As `fields` in a snapshot.
static func describe(world: RefCounted) -> Array:
	return fields(world).map(
		func(field: Place) -> Dictionary:
			var about := {"place": field.id, "state": field.crop["state"]}
			if about["state"] == RIPE:
				about["left"] = field.crop["left"]
			if about["state"] == EMPTY and field.crop.get("harvested", false):
				about["harvested"] = true
			if "blessed" in field.crop:
				about["blessed"] = true
			return about
	)


## How much a harvest is of the usual, by what the village knows and what stands in it.
static func harvest_share(world: RefCounted) -> float:
	return world.techs.farming_harvest() * BuildingEffects.product("harvest_factor", world)


## Once a game day, at midnight: the crops go with the season.
func step(world: RefCounted) -> void:
	BuildingEffects.teach(world)
	if world.calendar.minute_of_day(world.tick) != 0:
		return
	var season: int = world.calendar.season(world.tick)
	var harvest := harvest_share(world)
	for field: Place in fields(world):
		var was_growing: bool = field.crop["state"] == GROWING
		if was_growing:
			var today: float = world.weather.field_effect(
				world.terraform.drought_left(field, world)
			)
			var so_far: float = field.crop.get("weather", 0.0) + today
			field.crop["weather"] = snappedf(so_far, WEATHER_STEP)
		var better := 1.0
		if field.silt_year == world.calendar.year(world.tick):
			better += world.floods.silt()
		better *= field.crop.get("blessed", 1.0)
		_grow(field.crop, season, harvest * better, world.weather.field_most())
		if was_growing and field.crop["state"] == RIPE:
			_ripe += 1
			_normal += roundi(_rules["harvest"] * harvest)
	if season not in [SUMMER, AUTUMN] and _ripe > 0:
		_set_seed_aside(world)


static func is_time_to_start(world: RefCounted) -> bool:
	var day: int = world.calendar.day(world.tick)
	if world.calendar.season(world.tick) == SPRING:
		return day <= Calendar.DAYS_PER_SEASON - STARTS_UNTIL
	return world.calendar.season(world.tick) == WINTER and day > DAYS_PER_SUMMER - STARTS_BEFORE


## After the harvest: what came in decides how many fields there's seed for. In all, it can't
## make more than a few bad years in a row.
func _set_seed_aside(world: RefCounted) -> void:
	var share := float(_harvested) / _normal
	world.mistakes.harvested(share, world)
	var poor: float = _seed_rules["poor_harvest_below"]
	var had_little := fields_with_seed != ENOUGH
	fields_with_seed = ENOUGH
	if not _seed_rules["on"] or share >= poor:
		_bad_years = 0
	elif _bad_years >= _seed_rules["max_bad_years"]:
		_bad_years = 0
		_tell("The harvest was poor again, but they found wild seed", world)
	else:
		_bad_years += 1
		fields_with_seed = clampi(ceili(_ripe * share / poor), 1, _ripe)
		var fields_text := "%d field%s" % [fields_with_seed, "" if fields_with_seed == 1 else "s"]
		_tell("The harvest was poor, and left seed for only %s" % fields_text, world)
	if had_little and fields_with_seed == ENOUGH and _bad_years == 0 and share >= poor:
		_tell("The harvest was good, and there's seed enough again", world)
	_ripe = 0
	_normal = 0
	_harvested = 0


## Whether this empty field can be planted: it was begun already, or there's seed left.
func _has_seed(field: Place, world: RefCounted) -> bool:
	if fields_with_seed == ENOUGH or field.crop["minutes"] > 0.0:
		return true
	var begun := fields(world).filter(
		func(other: Place) -> bool:
			return other.crop["state"] == PLANTED or other.crop["minutes"] > 0.0
	)
	return begun.size() < fields_with_seed


func save_seed() -> Dictionary:
	return {
		"fields": fields_with_seed,
		"ripe": _ripe,
		"normal": _normal,
		"harvested": _harvested,
		"bad_years": _bad_years,
	}


func load_seed(saved: Dictionary) -> void:
	fields_with_seed = int(saved.get("fields", ENOUGH))
	_ripe = int(saved.get("ripe", 0))
	_normal = int(saved.get("normal", 0))
	_harvested = int(saved.get("harvested", 0))
	_bad_years = int(saved.get("bad_years", 0))


## The god makes this year's harvest of a field `better` times as big. Returns false if nothing
## can grow there before next spring.
func bless(field: Place, better: float, world: RefCounted) -> bool:
	if field.crop["state"] == EMPTY and world.calendar.season(world.tick) != SPRING:
		return false
	field.crop["blessed"] = better
	if field.crop["state"] == RIPE:
		field.crop["left"] = roundi(field.crop["left"] * better)
	return true


## Water stands on a field: part of what grows or is ripe there is lost, and the silt makes next
## year's harvest better (#345).
func flood(field: Place, loss: float, world: RefCounted) -> void:
	hail(field, loss)
	field.silt_year = world.calendar.year(world.tick) + 1


## Part of what grows or is ripe there is lost.
func hail(field: Place, loss: float) -> void:
	if field.crop["state"] == RIPE:
		field.crop["left"] = roundi(field.crop["left"] * (1.0 - loss))
	elif field.crop["state"] == GROWING:
		var so_far: float = field.crop.get("weather", 0.0) - loss
		field.crop["weather"] = snappedf(so_far, WEATHER_STEP)


## `harvest` is what known techs do to the harvest (#310), and `weather_most` how much a whole
## summer's weather can (#344).
func _grow(crop: Dictionary, season: int, harvest: float, weather_most := 1.0) -> void:
	if crop["state"] == GROWING:
		crop["tended"] += int(crop["minutes"] >= _rules["tend_minutes"])
		crop["minutes"] = 0.0
	var is_due := {
		PLANTED: season != SPRING,
		GROWING: season != SUMMER,
		RIPE: season != AUTUMN,
		EMPTY: season != SPRING,
	}
	if not is_due[crop["state"]]:
		return
	match crop["state"]:
		PLANTED:
			crop.erase("harvested")
			crop.merge({"state": GROWING, "minutes": 0.0, "tended": 0, "weather": 0.0}, true)
		GROWING:
			var weather := clampf(crop.get("weather", 0.0), -weather_most, weather_most)
			var ripe := _yield(crop["tended"], harvest * (1.0 + weather))
			crop.merge({"state": RIPE, "left": ripe}, true)
		_:
			# The stubble stands until they plant again, or until summer.
			if crop["state"] == RIPE:
				crop["harvested"] = true
			elif season == SUMMER:
				crop.erase("harvested")
			crop.erase("blessed")
			crop.merge(NOTHING_YET, true)  # what wasn't planted or harvested in time is lost


func _yield(tended: int, harvest: float) -> int:
	var untended: float = _rules["untended_share"]
	var share := untended + (1.0 - untended) * minf(float(tended) / DAYS_PER_SUMMER, 1.0)
	return roundi(_rules["harvest"] * share * harvest)


## Whether there's anything to do at a field today.
func has_work(field: Place, world: RefCounted) -> bool:
	var crop := field.crop
	match crop["state"]:
		EMPTY:
			return (
				world.calendar.season(world.tick) == SPRING
				and _has_seed(field, world)
				and _is_wanted(field, world)
			)
		GROWING:
			return crop["minutes"] < _rules["tend_minutes"]
		RIPE:
			return crop["left"] > 0
	return false


## Whether this empty field is one of those they plant this spring. Counted once a tick, because
## everyone who looks for work asks it for every field.
func _is_wanted(field: Place, world: RefCounted) -> bool:
	if field.crop["minutes"] > 0.0:
		return true
	if _counted_tick != world.tick:
		_counted_tick = world.tick
		var planted := fields(world).filter(
			func(other: Place) -> bool:
				return other.crop["state"] != EMPTY or other.crop["minutes"] > 0.0
		)
		_wants_more = planted.size() < world.food_year.fields_to_plant(world)
	return _wants_more


## How many the village needs today: one for every few fields with something to do.
func farmers_needed(world: RefCounted) -> int:
	var busy := fields(world).filter(has_work.bind(world))
	var pens: int = world.animals.pens(world).filter(world.animals.has_work.bind(world)).size()
	return ceili((busy.size() + pens) / float(FIELDS_PER_FARMER))


static func _tell(line: String, world: RefCounted) -> void:
	world.happenings.tell("harvest", line, [], world, {"cause": "nature"})


## How long the food in the stores lasts everyone.
static func days_of_food(world: RefCounted) -> float:
	var stock: Dictionary = world.stores.totals(world)
	var food := 0.0
	for item: String in Items.foods():
		food += stock.get(item, 0) * Items.food(item)
	var eaten: float = world.routine.hunger_a_day() * world.entities_of("villager").size()
	return food / eaten if eaten > 0.0 else INF


func is_food_short(world: RefCounted) -> bool:
	return days_of_food(world) < _rules["food_days"]


## What a field gives in a normal year.
func usual_harvest() -> float:
	return _rules["harvest"]


## Whether they need crops. A field that isn't planted in spring feeds nobody until autumn of the
## next year, so a month of food in the stores is no reason to skip it. And when the village waits
## with more people, full stores after a harvest aren't either: they'd wait forever.
func needs_crops(world: RefCounted) -> bool:
	if days_of_food(world) < _rules["food_days"] * CROPS_AHEAD:
		return true
	return world.food_year.is_short(world)


## The nearest field with something to do that nobody else is at. {} if there's none.
func task_for(villager: Villager, world: RefCounted) -> Dictionary:
	var free := fields(world).filter(
		func(field: Place) -> bool:
			return has_work(field, world) and not _is_taken(field, villager, world)
	)
	var field: Place = Place.nearest(free, villager, world)
	return {} if field == null else {"id": FARM, "target": field.id, "until_tick": 0}


static func _is_taken(field: Place, villager: Villager, world: RefCounted) -> bool:
	return world.entities_of("villager").any(
		func(other: Villager) -> bool:
			return (
				other != villager
				and other.task.get("id") == FARM
				and other.task["target"] == field.id
			)
	)


## One tick of farming, for someone who isn't on the way to do it. With `is_time_up` they only
## bring in what they have. Returns false once there's nothing left for them to do here.
func step_work(villager: Villager, task: Dictionary, is_time_up: bool, world: RefCounted) -> bool:
	var field: Place = world.entities[task["target"]]
	var is_done := is_time_up or not has_work(field, world)
	var in_hands: int = villager.carrying.get(field.grows, 0)
	var has_other := villager.carrying.size() > int(in_hands > 0)
	if (
		has_other
		or in_hands >= world.carts.load_of(villager, field.grows, world)
		or (is_done and in_hands > 0)
	):
		return world.stores.put_away(villager, world)
	if is_done:
		return false
	if villager.place != field.id:
		if field.crop["state"] == RIPE:
			world.carts.take(villager, field, world)
		return villager.walk_to(field.id, world)
	_work_a_minute(villager, task, field, world)
	return true


func _work_a_minute(villager: Villager, task: Dictionary, field: Place, world: RefCounted) -> void:
	var pace: float = world.routine.work_pace(villager, world) * world.tools.speed_of(villager)
	world.tools.wear(villager, pace / MINUTES_PER_HOUR, world)
	var crop := field.crop
	crop["by"] = villager.id
	if crop["state"] == RIPE:
		task["minutes"] = task.get("minutes", 0.0) + pace
		if task["minutes"] >= _rules["harvest_minutes_per_unit"]:
			task["minutes"] = 0.0
			crop["left"] -= 1
			_harvested += 1
			world.stores.make(villager, field.grows, 1, CROPS)
		return
	crop["minutes"] += pace
	if crop["state"] == EMPTY and crop["minutes"] >= _rules["plant_minutes"]:
		crop.merge({"state": PLANTED, "minutes": 0.0}, true)


## For example "planting", for someone at a field.
static func doing_text(field: Place) -> String:
	return {EMPTY: "planting", GROWING: "tending", RIPE: "harvesting"}.get(
		field.crop["state"], "working"
	)
