extends RefCounted
## The one way through a fence. The sim's people walk around fields and pens, so whoever works
## inside one goes around to its gate, and through it.

const PlacedModel := preload("res://client/placed_model.gd")

## How far in front of the fence and behind it the way through begins and ends, in metres.
const STEP := 0.55
## How far from the fence they walk around it, and how close a way may pass by.
const AROUND := 0.6
const CLOSE := 0.35

var outside := Vector2.ZERO
var inside := Vector2.ZERO

var _fence: Rect2


## `size` is as wide and deep as the fence, and its gap is in the middle of the front.
func _init(model: PlacedModel, size: Vector2) -> void:
	outside = _on_island(model, Vector3(0.0, 0.0, size.y / 2.0 + STEP))
	inside = _on_island(model, Vector3(0.0, 0.0, size.y / 2.0 - STEP))
	var corner := _on_island(model, Vector3(size.x / 2.0, 0.0, size.y / 2.0))
	var middle := Vector2(model.position.x, model.position.z)
	var half := (corner - middle).abs()
	_fence = Rect2(middle - half, half * 2.0)


func is_same(other: RefCounted) -> bool:
	return other != null and other.outside == outside and other.inside == inside


func encloses(at: Vector2) -> bool:
	return _fence.has_point(at)


## Through the gap, from wherever they are inside.
func way_out(at: Vector2) -> Array[Vector2]:
	if at.distance_to(outside) <= inside.distance_to(outside):
		return [outside]
	return [inside, outside]


## The corners to walk by from one place outside the fence to another.
func around(from: Vector2, to: Vector2) -> Array[Vector2]:
	var best: Array[Vector2] = []
	if not _crosses(from, to):
		return best
	var clear := _clear_of_it(from)
	if clear != from:  # right beside the fence, where every way seems to cross it
		best.append(clear)
		best.append_array(around(clear, to))
		return best
	var room := _fence.grow(AROUND)
	var corners: Array[Vector2] = [
		room.position,
		Vector2(room.end.x, room.position.y),
		room.end,
		Vector2(room.position.x, room.end.y),
	]
	var shortest := INF
	for i in corners.size():
		for turn: int in [1, 3]:
			for count in range(1, 4):
				var way: Array[Vector2] = []
				for n in count:
					way.append(corners[(i + n * turn) % 4])
				var length := _length(from, way, to)
				if length < shortest:
					shortest = length
					best = way
	return best


## The closest spot that's far enough from the fence to walk around it.
func _clear_of_it(at: Vector2) -> Vector2:
	if not _fence.grow(CLOSE).has_point(at):
		return at
	var room := _fence.grow(AROUND)
	var sides: Array[Vector2] = [
		Vector2(room.position.x, at.y),
		Vector2(room.end.x, at.y),
		Vector2(at.x, room.position.y),
		Vector2(at.x, room.end.y),
	]
	var best := sides[0]
	for side in sides:
		if at.distance_to(side) < at.distance_to(best):
			best = side
	return best


## INF when it goes through the fence.
func _length(from: Vector2, way: Array[Vector2], to: Vector2) -> float:
	var total := 0.0
	var at := from
	for point: Vector2 in way + [to]:
		if _crosses(at, point):
			return INF
		total += at.distance_to(point)
		at = point
	return total


func _crosses(from: Vector2, to: Vector2) -> bool:
	var area := _fence.grow(CLOSE)
	if area.has_point(from.lerp(to, 0.5)):
		return true
	var corners: Array[Vector2] = [
		area.position,
		Vector2(area.end.x, area.position.y),
		area.end,
		Vector2(area.position.x, area.end.y),
	]
	for i in 4:
		if (
			Geometry2D.segment_intersects_segment(from, to, corners[i], corners[(i + 1) % 4])
			!= null
		):
			return true
	return false


static func _on_island(model: PlacedModel, spot: Vector3) -> Vector2:
	var there := model.transform * spot
	return Vector2(there.x, there.z)
