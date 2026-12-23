extends RefCounted
## A house that nobody lives in falls apart slowly (#535): first the roof, then the walls, until
## it's a ruin that nobody can live in any more. Whoever moves in before that puts it in order.
## `decay_days` is among the numbers of `rebuilding` in the config.

const Households := preload("res://households.gd")
const Place := preload("res://place.gd")

## Somebody who moves in mends in a day what took so many. A placeholder.
const MENDS := 10

const SLEEP := "sleep"

var _days := 1


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_days = int(config["rebuilding"]["decay_days"])


## Once a day, at midnight.
func step(world: RefCounted) -> void:
	if world.calendar.minute_of_day(world.tick) != 0:
		return
	var lived_in := {}
	for villager: RefCounted in world.entities_of("villager"):
		lived_in[villager.house] = true
	for house: Place in Households.houses(world):
		if house.id in lived_in:
			house.empty_days = maxi(house.empty_days - MENDS, 0)
			continue
		house.empty_days += 1
		if house.empty_days >= _days:
			_fall_in(house, world)


## It stays where it is, but it's no home any more.
func _fall_in(house: Place, world: RefCounted) -> void:
	house.provides.erase(SLEEP)
	world.happenings.tell(
		"ruin",
		"The %s stood empty for years and fell in" % house.name_in_text(),
		[],
		world,
		{"where": house.id}
	)


## 0 as it was, 1 a ruin, as `decay` of a house in a snapshot.
func share(house: Place) -> float:
	return clampf(house.empty_days / float(_days), 0.0, 1.0)


## Those that nobody can live in any more, in the order they came to be.
func all(world: RefCounted) -> Array:
	return world.entities_of("place").filter(
		func(place: Place) -> bool: return place.empty_days >= _days
	)
