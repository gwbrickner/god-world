extends RefCounted
## Fishing spots, forests and the like grow back slower the emptier they are (decision 0046,
## #318). Gatherers leave nearly empty ones alone while there's another. The village notices when
## a place is overused, and when it has recovered. The numbers are `overuse` in the config, and
## with `on` false everything grows back at the same rate.
##
## The items are listed, because stone, clay and ore don't grow: theirs stays as it is.

const Place := preload("res://place.gd")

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


## These places without the nearly empty ones, unless that's all there is.
func leave_alone(places: Array) -> Array:
	var others := places.filter(
		func(place: Place) -> bool:
			return not _applies(place) or _share(place) >= _rules["avoid_below"]
	)
	return places if others.is_empty() else others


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
			world.chronicle.add(world.tick, "Too much was taken from the %s" % name)
		elif place.is_overused and _share(place) >= _rules["recovered_from"]:
			place.is_overused = false
			world.chronicle.add(world.tick, "The %s recovered" % name)
