extends "res://client/way_in.gd"
## The way to a seat by a campfire: around behind the logs, and never through the flames.

## People walk so far from its middle, in metres, and turn a little every so many radians.
const WALKS := 2.95
const TURNS := 0.45
## This close to it somebody is in their place.
const THERE := 0.4
## And from here on they know their way.
const CLOSE := 5.0

var _middle: Vector2


func _init(middle: Vector2, place: Vector2) -> void:
	_middle = middle
	inside = place
	outside = middle + middle.direction_to(place) * WALKS


func takes_over(at: Vector2) -> bool:
	return at.distance_to(_middle) < CLOSE


func encloses(at: Vector2) -> bool:
	return at.distance_to(inside) < THERE


func around(from: Vector2, to: Vector2) -> Array[Vector2]:
	var found: Array[Vector2] = []
	var closest := Geometry2D.get_closest_point_to_segment(_middle, from, to)
	if closest.distance_to(_middle) >= WALKS - 0.1:
		return found  # it isn't in the way
	var start := (from - _middle).angle()
	var turn := angle_difference(start, (to - _middle).angle())
	var count := ceili(absf(turn) / TURNS)
	for i in count + 1:
		found.append(_middle + Vector2.from_angle(start + turn * i / maxf(count, 1.0)) * WALKS)
	return found
