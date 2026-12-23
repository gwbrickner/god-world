extends RefCounted
## Fishing spots, forests and the like grow back slower the emptier they are (decision 0046,
## #318). Gatherers leave places that are running low alone, unless the village goes hungry
## otherwise. It notices when a place is overused, and when it has recovered. The numbers are
## `overuse` in the config, and with `on` false everything grows back at the same rate.
##
## The items are listed, because stone, clay and ore don't grow: theirs stays as it is.

const Farming := preload("res://farming.gd")
const Items := preload("res://items.gd")
const Place := preload("res://place.gd")

const WOOD := "wood"

var is_on := true

var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["overuse"]
	is_on = _rules["on"]


func _applies(place: Place) -> bool:
	return is_on and "amount" in place.resource and place.resource["item"] in _rules["items"]


## How full a place is, 0 to 1.
static func _share(place: Place) -> float:
	return place.left / place.resource["amount"]


## How much of its usual rate it grows back at today.
func regrowth(place: Place) -> float:
	if not _applies(place):
		return 1.0
	return lerpf(_rules["slowest"], 1.0, clampf(_share(place) / _rules["full_rate_from"], 0.0, 1.0))


## These places without the ones that need to grow back. If that's all there are, food waits until
## the village would go hungry without it, and wood until it's cold and there's none for the fires.
## Building waits for the trees. Reed they take anyway.
func leave_alone(places: Array, world: RefCounted) -> Array:
	var others := places.filter(
		func(place: Place) -> bool:
			return not _applies(place) or _share(place) >= _rules["avoid_below"]
	)
	if not others.is_empty() or places.is_empty():
		return others
	var item: String = places[0].resource["item"]
	if item == WOOD:
		return places if world.cold.needs_wood_now(world) else []
	var is_hungry: bool = (
		world.routine == null or Farming.days_of_food(world) < _rules["hungry_days"]
	)
	return places if is_hungry or item not in Items.foods() else []


## Once a game day, at midnight, before anything grows back.
func step(world: RefCounted) -> void:
	if world.calendar.minute_of_day(world.tick) != 0:
		return
	for place: Place in world.entities_of("place"):
		if not _applies(place):
			place.is_overused = false
			continue
		var name := place.label.to_lower().trim_prefix("the ")
		if not place.is_overused and _share(place) < _rules["overused_below"]:
			place.is_overused = true
			var line := "Too much was taken from the %s" % name
			world.happenings.tell("land", line, [], world, {"where": place.id})
		elif place.is_overused and _share(place) >= _rules["recovered_from"]:
			place.is_overused = false
			var line := "The %s recovered" % name
			world.happenings.tell("land", line, [], world, {"where": place.id})
