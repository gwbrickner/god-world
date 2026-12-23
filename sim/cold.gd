extends RefCounted
## Cold (#345). In the cold, people lose warmth: fastest outside and in the wet. A lit hearth
## brings it back, and burns wood from the stores. Who's cold for long gets tired and falls sick
## more easily, elders and small children most. Nobody dies of the cold itself. The numbers are
## `cold` in the config.

const Light := preload("res://light.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const WARMTH := "warmth"
const WOOD := "wood"
const NATURE := "nature"
const MINUTES_PER_HOUR := 60
const MINUTES_PER_DAY := 1440
const DAYS_PER_YEAR := 40
const DAYS_PER_SEASON := 10

## What an hour gives back when it isn't cold.
const MILD_PER_HOUR := 15.0

## From this much warmth down, being cold makes them sick more easily.
const SICK_BELOW := 30.0

var is_on := true

var _rules: Dictionary


## Takes the parsed content/config/world.json. Without weather nothing is ever cold.
func _init(config: Dictionary) -> void:
	_rules = config["cold"]
	is_on = _rules["on"] and config["weather"]["on"]


func is_cold(world: RefCounted) -> bool:
	return is_on and world.weather.temperature(world) < _rules["below"]


## Once an hour: fires first, then people.
func step(world: RefCounted) -> void:
	if not is_on or world.tick % MINUTES_PER_HOUR != 0:
		return
	var degrees: float = _rules["below"] - world.weather.temperature(world)
	if degrees > 0.0:
		for house: Place in Light.homes(world):
			_keep_fire(house, world)
	for villager: Villager in world.entities_of("villager"):
		var change := MILD_PER_HOUR if degrees <= 0.0 else _change(villager, degrees, world)
		villager.set_need(WARMTH, villager.needs.get(WARMTH, 100.0) + change)
		villager.hours_cold += int(change < 0.0 and villager.needs[WARMTH] < SICK_BELOW)


## An hour in the cold.
func _change(villager: Villager, degrees: float, world: RefCounted) -> float:
	var where := world.entities.get(villager.place) as Place
	var is_home := villager.place == villager.house and not villager.is_walking()
	if is_home and where != null and not is_torn(where, world):
		if has_fire(where, world):
			return _rules["hearth_per_hour"]
		return -degrees * _rules["outside_per_hour_per_degree"] * _rules["house_factor"]
	var loses: float = degrees * _rules["outside_per_hour_per_degree"]
	if world.weather.is_wet():
		loses *= _rules["wet_factor"]
	return -loses


## While someone's home, the hearth burns a piece of wood every few hours.
func _keep_fire(house: Place, world: RefCounted) -> void:
	if has_fire(house, world) or is_torn(house, world) or not Light.is_someone_home(house, world):
		return
	var store := Light.nearest_with(house, WOOD, 1, world)
	if store != null and world.stores.use(store, WOOD, 1) == 1:
		house.fire_until = world.tick + int(_rules["hours_per_wood"]) * MINUTES_PER_HOUR
		return
	var today: int = world.calendar.days_elapsed(world.tick)
	if house.cold_day < 0 or house.cold_day / DAYS_PER_SEASON != today / DAYS_PER_SEASON:
		var name := house.label.to_lower().trim_prefix("the ")
		var more := {"where": house.id, "cause": NATURE}
		var line := "There's no wood left for a fire in the %s" % name
		world.happenings.tell("cold_house", line, [], world, more)
	house.cold_day = today


static func has_fire(house: Place, world: RefCounted) -> bool:
	return world.tick < house.fire_until and not is_torn(house, world)


## With the roof open it's as cold inside as outside, and under a sail too.
static func is_torn(house: Place, world: RefCounted) -> bool:
	return world.tick < house.torn_until or not house.shelter.is_empty()


## Whether they drop what they're doing to warm up at home. They stay until they're warm again.
func goes_home(villager: Villager, world: RefCounted) -> bool:
	if not is_on or villager.house not in world.entities:
		return false
	var warmth: float = villager.needs.get(WARMTH, 100.0)
	if villager.is_warming:
		villager.is_warming = warmth < _rules["warm_again"] and is_cold(world)
	elif warmth < _rules["too_cold"] and is_cold(world):
		var house: Place = world.entities[villager.house]
		villager.is_warming = (
			has_fire(house, world)
			or not is_torn(house, world) and Light.nearest_with(house, WOOD, 1, world) != null
		)
	return villager.is_warming


## How much more tired the last day's cold made them.
func tiredness_from(villager: Villager) -> float:
	return villager.hours_cold * _rules["tired_per_hour"] if is_on else 0.0


## How much likelier they are to fall sick now.
func sick_factor(villager: Villager, world: RefCounted) -> float:
	if not is_on or villager.needs.get(WARMTH, 100.0) >= SICK_BELOW:
		return 1.0
	var is_weak: bool = (
		world.ageing.is_small(villager) or world.ageing.stage_of(villager) == "elder"
	)
	return _rules["weak_sick_factor" if is_weak else "sick_factor"]


## How much more wood than usual the village wants, so that it lasts the winter.
func firewood_wanted(world: RefCounted) -> float:
	if not is_on:
		return 0.0
	var day: int = world.calendar.days_elapsed(world.tick) % DAYS_PER_YEAR
	var from: int = int(_rules["stock_from_day"])
	if day < from:
		return 0.0
	var winter := DAYS_PER_YEAR * 3 / 4
	var left := 1.0 if day < winter else (DAYS_PER_YEAR - day) / float(DAYS_PER_YEAR - winter)
	return Light.homes(world).size() * _rules["wood_per_house"] * left


## Whether it's cold and the stores don't have a day's wood for every hearth.
func needs_wood_now(world: RefCounted) -> bool:
	if not is_cold(world):
		return false
	var a_day: float = 24.0 / _rules["hours_per_wood"]
	return world.stores.totals(world).get(WOOD, 0) < Light.homes(world).size() * a_day


## For a morning plan, or "".
func needs_line(world: RefCounted) -> String:
	var wanted := firewood_wanted(world)
	var there: int = world.stores.totals(world).get(WOOD, 0)
	if wanted == 0.0 or there >= wanted / 2.0:
		return ""
	return "There isn't enough firewood for the winter: %d of about %d wood" % [there, wanted]
