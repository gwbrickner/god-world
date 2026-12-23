extends RefCounted
## Finds walking paths on a round, flat island around solid round places.
##
## Every place gets a ring of points just outside its footprint. Villagers
## stand on them, and walk along straight lines between them that stay clear of
## every place. The island is round, so a line between two points on it never
## leaves it.
##
## A shortest path only turns at a point where it grazes the ring, so points are
## only linked by lines that graze both their rings. That's a small part of all the
## lines, which keeps adding a place and finding a path quick on a full island.

## How far villagers keep from a footprint and from the shore, in meters.
const CLEARANCE := 0.5

const RING_POINTS := 16

## How many ends of paths to remember at most.
const MOST_ENDS := 4000

## Lines along a ring touch the clearance exactly, so allow for rounding.
const ROUNDING := 0.01

## The ids of a path's own two points, while it's being looked for.
const FROM_ID := 0
const TO_ID := 1


class RingPoint:
	extends RefCounted
	var id := 0
	var position := Vector2.ZERO
	var center := Vector2.ZERO  # of its place
	var reach := 0.0  # how close to the center a line may pass

	## The point before or after it is missing, because something else is there. A
	## path can turn here without grazing the ring, so any line will do.
	var is_loose := false


var _island_radius: float
var _centers := PackedVector2Array()
var _reaches := PackedFloat32Array()
var _rings: Dictionary[String, Array] = {}  # place id -> RING_POINTS RingPoints or nulls
var _points: Dictionary[int, RingPoint] = {}
var _graph := AStar2D.new()
var _next_id := TO_ID + 1
## Where a path starts or ends -> the ids of the points it links to. Villagers set off from and
## walk to the same few spots over and over. Forgotten when a place is added.
var _links_from: Dictionary[Vector2, Array] = {}
## Point id -> which stretch of the map it's in (points linked to each other share one). Made when
## first asked for, forgotten when a place is added.
var _stretch_of: Dictionary[int, int] = {}
## Where a path was going to -> the stretches that can be reached from there.
var _reached_from: Dictionary[Vector2, Dictionary] = {}


func _init(island_radius: float, places: Array) -> void:
	_island_radius = island_radius
	for place: RefCounted in places:
		add_place(place)


## Changes only what the place affects. The result is the same as starting over
## with all the places in the same order.
func add_place(place: RefCounted) -> void:
	_links_from.clear()
	_stretch_of.clear()
	_reached_from.clear()
	var reach: float = place.radius + CLEARANCE
	_centers.append(place.position)
	_reaches.append(reach)
	var changed := _clear_points()
	_cut_links(place.position, reach)

	var ring := []
	# The middle of a ring's edge is its closest point to the footprint.
	var ring_radius := reach / cos(PI / RING_POINTS)
	for i in RING_POINTS:
		var at: Vector2 = place.position + Vector2.from_angle(TAU * i / RING_POINTS) * ring_radius
		if not can_stand_on(at):
			ring.append(null)
			continue
		var point := RingPoint.new()
		point.id = _next_id
		_next_id += 1
		point.position = at
		point.center = place.position
		point.reach = reach
		ring.append(point)
		_points[point.id] = point
		_graph.add_point(point.id, at)
		changed.append(point)
	_rings[place.id] = ring
	_loosen(ring)
	for point: RingPoint in changed:
		_link(point)


## Points around a place where a villager can stand.
func spots_at(place_id: String) -> PackedVector2Array:
	var spots := PackedVector2Array()
	for point: RingPoint in _rings[place_id]:
		if point != null:
			spots.append(point.position)
	return spots


## Whether a point is on the island and clear of every place.
func can_stand_on(point: Vector2) -> bool:
	return point.length() <= _island_radius - CLEARANCE and is_clear(point, point)


## Whether the straight line between two points stays clear of every place.
func is_clear(from: Vector2, to: Vector2) -> bool:
	for i in _centers.size():
		if _is_blocked_by(_centers[i], _reaches[i], from, to):
			return false
	return true


## The points to walk through to get from one point to another, without the
## first. Empty if there's no way.
func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	if is_clear(from, to):
		return PackedVector2Array([to])
	_add_end(FROM_ID, from)
	_add_end(TO_ID, to)
	var path := _graph.get_point_path(FROM_ID, TO_ID)
	_graph.remove_point(TO_ID)
	_graph.remove_point(FROM_ID)
	return path.slice(1)


## Whether find_path() would find a way, without finding it: a point it could set off for from
## here has to be in the same stretch of the map as one that can be reached from there.
func has_path(from: Vector2, to: Vector2) -> bool:
	if is_clear(from, to):
		return true
	if _stretch_of.is_empty():
		_find_stretches()
	if to not in _reached_from:
		var found := {}
		for id in _points:
			if _can_turn_at(_points[id], to) and is_clear(to, _points[id].position):
				found[_stretch_of[id]] = true
		_reached_from[to] = found
	var reached: Dictionary = _reached_from[to]
	if reached.is_empty():
		return false
	for id in _points:
		var other := _points[id]
		if (
			_stretch_of[id] in reached
			and _can_turn_at(other, from)
			and is_clear(from, other.position)
		):
			return true
	return false


func _find_stretches() -> void:
	var next := 0
	for id in _points:
		if id in _stretch_of:
			continue
		var todo := [id]
		_stretch_of[id] = next
		while not todo.is_empty():
			for other in _graph.get_point_connections(todo.pop_back()):
				if other not in _stretch_of:
					_stretch_of[other] = next
					todo.append(other)
		next += 1


static func _is_blocked_by(center: Vector2, reach: float, from: Vector2, to: Vector2) -> bool:
	var nearest := Geometry2D.get_closest_point_to_segment(center, from, to)
	return nearest.distance_to(center) < reach - ROUNDING


## Removes the points the newest place stands on. Returns those next to them, which
## need more links from now on.
func _clear_points() -> Array:
	var loosened := []
	for place_id in _rings:
		var ring := _rings[place_id]
		var is_changed := false
		for i in RING_POINTS:
			var point: RingPoint = ring[i]
			if (
				point != null
				and _is_blocked_by(_centers[-1], _reaches[-1], point.position, point.position)
			):
				ring[i] = null
				is_changed = true
				_points.erase(point.id)
				_graph.remove_point(point.id)
		if is_changed:
			loosened.append_array(_loosen(ring))
	return loosened


## Marks the points next to a gap in their ring. Returns the ones that weren't yet.
func _loosen(ring: Array) -> Array:
	var loosened := []
	for i in RING_POINTS:
		var point: RingPoint = ring[i]
		if point == null or point.is_loose:
			continue
		if ring[i - 1] == null or ring[(i + 1) % RING_POINTS] == null:
			point.is_loose = true
			loosened.append(point)
	return loosened


## Removes the links that go through a new place.
func _cut_links(center: Vector2, reach: float) -> void:
	for id in _points:
		var from := _points[id].position
		for other in _graph.get_point_connections(id):
			if other > id and _is_blocked_by(center, reach, from, _points[other].position):
				_graph.disconnect_points(id, other)


func _link(point: RingPoint) -> void:
	for id in _points:
		var other := _points[id]
		if (
			other != point
			and _can_turn_at(other, point.position)
			and _can_turn_at(point, other.position)
			and is_clear(point.position, other.position)
		):
			_graph.connect_points(point.id, id)


func _add_end(id: int, position: Vector2) -> void:
	_graph.add_point(id, position)
	if position not in _links_from:
		if _links_from.size() >= MOST_ENDS:
			_links_from.clear()
		var links := []
		for other_id in _points:
			var other := _points[other_id]
			if _can_turn_at(other, position) and is_clear(position, other.position):
				links.append(other_id)
		_links_from[position] = links
	for other_id: int in _links_from[position]:
		_graph.connect_points(id, other_id)


## Whether a shortest path that comes from somewhere could turn at this point:
## walking straight on wouldn't go into the ring.
static func _can_turn_at(point: RingPoint, from: Vector2) -> bool:
	if point.is_loose:
		return true
	var step := point.position - from
	var off := absf(step.cross(point.center - point.position))
	return off >= (point.reach - ROUNDING) * step.length()
