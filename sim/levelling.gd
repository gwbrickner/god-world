extends RefCounted
## Level ground under what stands on the island, with a slope from there back to the hills.
## The heights themselves are in ground.gd.

const Place := preload("res://place.gd")

## The slope from level ground back to the hills, in metres.
const SLOPE := 8.0

## So far around a place the ground belongs to it, and nothing else changes it, in metres.
const EDGE := 0.5


## Makes the ground flat under a new place, at its height in the middle, with a slope around it.
## What belongs to other places stays as it is, also when that makes a steep bank between them.
static func level(place: Place, world: RefCounted) -> void:
	var others: Array = world.entities_of("place").filter(
		func(other: Place) -> bool: return other != place
	)
	around(place.position, place.radius, others, world.ground)


static func around(at: Vector2, radius: float, others: Array, ground: RefCounted) -> void:
	if not ground.is_made():
		return
	var flat: int = ground.height_at(at)
	for cell: int in ground.cells_within(at, radius + SLOPE):
		var spot: Vector2 = ground.spot_of(cell)
		if ground.is_water[cell] or belongs_to_any(others, spot):
			continue
		var beyond := spot.distance_to(at) - radius
		var share := smoothstep(0.0, SLOPE, beyond)
		ground.heights[cell] = roundi(lerpf(flat, ground.heights[cell], share))
	ground.version += 1


## Once for each world: whatever the slope around another place has buried is level again, at the
## height of its middle. Nothing beyond their own ground moves. `ground` is the world's, also
## while it's being made.
static func flatten_buildings(world: RefCounted, ground: RefCounted) -> void:
	for place: Place in world.entities_of("place"):
		var is_house: bool = place.is_store or not place.provides.is_empty()
		if not is_house and place.building.is_empty():
			continue
		var flat: int = ground.height_at(place.position)
		for cell: int in ground.cells_within(place.position, place.radius + EDGE):
			if not ground.is_water[cell]:
				ground.heights[cell] = flat
	ground.is_flat = true
	ground.version += 1


static func belongs_to_any(places: Array, spot: Vector2) -> bool:
	return places.any(
		func(place: Place) -> bool: return spot.distance_to(place.position) <= place.radius + EDGE
	)
