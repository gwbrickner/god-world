extends RefCounted
## How PathFinder worked before #182: links every two points that see each other.
## Slow, but simple, so the tests compare paths with it.
## Finds walking paths on a round, flat island around solid round places.
##
## Every place gets a ring of points just outside its footprint. Villagers
## stand on them, and walk along straight lines between them that stay clear of
## every place. The island is round, so a line between two points on it never
## leaves it.

## How far villagers keep from a footprint and from the shore, in meters.
const CLEARANCE := 0.5

const RING_POINTS := 16

## Lines along a ring touch the clearance exactly, so allow for rounding.
const ROUNDING := 0.01

var _island_radius: float
var _places: Array
var _rings: Dictionary[String, PackedVector2Array] = {}
var _graph := AStar2D.new()


func _init(island_radius: float, places: Array) -> void:
	_island_radius = island_radius
	_places = places
	for place: RefCounted in places:
		var ring := PackedVector2Array()
		# The middle of a ring's edge is its closest point to the footprint.
		var ring_radius: float = (place.radius + CLEARANCE) / cos(PI / RING_POINTS)
		for i in RING_POINTS:
			var point: Vector2 = (
				place.position + Vector2.from_angle(TAU * i / RING_POINTS) * ring_radius
			)
			if can_stand_on(point):
				ring.append(point)
		_rings[place.id] = ring
		for point in ring:
			_add_point(point)


## Points around a place where a villager can stand.
func spots_at(place_id: String) -> PackedVector2Array:
	return _rings[place_id]


## Whether a point is on the island and clear of every place.
func can_stand_on(point: Vector2) -> bool:
	return point.length() <= _island_radius - CLEARANCE and is_clear(point, point)


## Whether the straight line between two points stays clear of every place.
func is_clear(from: Vector2, to: Vector2) -> bool:
	for place: RefCounted in _places:
		var nearest := Geometry2D.get_closest_point_to_segment(place.position, from, to)
		if nearest.distance_to(place.position) < place.radius + CLEARANCE - ROUNDING:
			return false
	return true


## The points to walk through to get from one point to another, without the
## first. Empty if there's no way.
func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	if is_clear(from, to):
		return PackedVector2Array([to])
	var from_id := _add_point(from)
	var to_id := _add_point(to)
	var path := _graph.get_point_path(from_id, to_id)
	_graph.remove_point(to_id)
	_graph.remove_point(from_id)
	return path.slice(1)


func _add_point(point: Vector2) -> int:
	var id := _graph.get_available_point_id()
	_graph.add_point(id, point)
	for other in _graph.get_point_ids():
		if other != id and is_clear(point, _graph.get_point_position(other)):
			_graph.connect_points(id, other)
	return id
