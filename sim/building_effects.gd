extends RefCounted
## What a building does for the whole village while one of its kind stands (#708): `harvest_factor`,
## and what it `teaches`. Each kind counts once, however many there are.

const Construction := preload("res://construction.gd")
const Place := preload("res://place.gd")


## The `place` part of each kind of building that stands, in id order.
static func standing(world: RefCounted) -> Array:
	var ids := {}
	for place: Place in world.entities_of("place"):
		if not place.building.is_empty() and place.is_built():
			ids[place.building] = true
	var sorted := ids.keys()
	sorted.sort()
	return sorted.map(func(id: String) -> Dictionary: return Construction.kind(id)["place"])


## All of them multiplied, 1 without any.
static func product(effect: String, world: RefCounted) -> float:
	var factor := 1.0
	for about: Dictionary in standing(world):
		factor *= about.get(effect, 1.0)
	return factor


## Once a day, at midnight: whoever works with it every day learns what comes next.
static func teach(world: RefCounted) -> void:
	if world.calendar.minute_of_day(world.tick) != 0:
		return
	for about: Dictionary in standing(world):
		var teaches: Dictionary = about.get("teaches", {})
		for id: String in teaches:
			world.techs.add_points(id, teaches[id], world, true)
