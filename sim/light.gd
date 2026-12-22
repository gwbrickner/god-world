extends RefCounted
## Lamps and hearths (decision 0046, #341). When it gets dark, every house takes a little oil from
## the stores if there is any, and whoever lives there sits up by the lamp for a while. The others
## go to bed early. Hearths burn when someone is home at mealtimes or in the cold. Clients get
## both, for smoke and glowing windows. The numbers are `light` and `hearth` in the config.

const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const OIL := "lamp_oil"

var is_on := true

var _rules: Dictionary
var _hearth: Dictionary
var _dark := 0
var _lamp_ends := 0


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["light"]
	_hearth = config["hearth"]
	is_on = _rules["on"]
	_dark = _minute(_rules["dark_from"])
	_lamp_ends = _minute(_rules["lamp_until"])


## Once a tick: lights the lamps when it gets dark.
func step(world: RefCounted) -> void:
	if not is_on or world.calendar.minute_of_day(world.tick) != _dark:
		return
	for house: Place in homes(world):
		if _take_oil(house, world):
			house.lamp_until = world.tick + _lamp_ends - _dark


func _take_oil(house: Place, world: RefCounted) -> bool:
	var need := int(_rules["oil"])
	var stores: Array = world.entities_of("place").filter(
		func(place: Place) -> bool: return world.stores.available(place.id, OIL, world) >= need
	)
	var best: Place = null
	for store: Place in stores:
		if best == null or _distance(store, house) < _distance(best, house):
			best = store
	return best != null and world.stores.use(best, OIL, need) == need


static func _distance(a: Place, b: Place) -> float:
	return a.position.distance_to(b.position)


## The houses that someone lives in.
static func homes(world: RefCounted) -> Array:
	var lived_in := {}
	for villager: Villager in world.entities_of("villager"):
		lived_in[villager.house] = true
	return world.entities_of("place").filter(
		func(place: Place) -> bool: return place.id in lived_in and place.is_built()
	)


static func is_lamp_lit(house: Place, world: RefCounted) -> bool:
	return world.tick < house.lamp_until


## Whether someone without a lamp goes to bed now, before the usual time.
func is_early_night(villager: Villager, world: RefCounted) -> bool:
	if not is_on or world.calendar.minute_of_day(world.tick) < _dark:
		return false
	var house := world.entities.get(villager.house) as Place
	return house != null and not is_lamp_lit(house, world)


## Whether someone still sits at home by the lamp, after the usual bedtime.
func sits_up(villager: Villager, world: RefCounted) -> bool:
	if not is_on or not world.is_bedtime():
		return false
	var house := world.entities.get(villager.house) as Place
	return house != null and is_lamp_lit(house, world)


## When someone is home, and it's time to cook or cold.
func is_hearth_lit(house: Place, world: RefCounted) -> bool:
	var is_home := func(villager: Villager) -> bool:
		return (
			villager.house == house.id and villager.place == house.id and not villager.is_walking()
		)
	if not world.entities_of("villager").any(is_home):
		return false
	var minute: int = world.calendar.minute_of_day(world.tick)
	var is_mealtime: bool = _hearth["meals"].any(
		func(meal: Array) -> bool: return minute >= _minute(meal[0]) and minute < _minute(meal[1])
	)
	return is_mealtime or _is_cold(world)


func _is_cold(world: RefCounted) -> bool:
	return (
		world.calendar.season(world.tick)
		in _hearth["cold_seasons"].map(func(season: float) -> int: return int(season))
	)


## "21:30" as minutes since midnight.
static func _minute(clock: String) -> int:
	return int(clock.get_slice(":", 0)) * 60 + int(clock.get_slice(":", 1))
