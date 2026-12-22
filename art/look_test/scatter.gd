class_name Scatter
extends RefCounted
## Decides where grass, flowers and stones go: thick along the path, the walls, the
## fence and the trees, and only a few tufts on open grass, so the eye can rest.

## No bushes here, in front of the cameras.
const OPEN := Vector2(1.0, 13.0)
const HOUSE_HALF := Vector2(2.5, 2.35)
const PATH_EDGE := 0.72

var spots := {}

var _random := RandomNumberGenerator.new()
var _path: PackedVector2Array
var _height_at: Callable
var _beds: Array[Rect2]
## Says where nothing grows: inside buildings and on trodden ground.
var _taken: Callable


func _init(
	path: PackedVector2Array, height_at: Callable, beds: Array[Rect2], taken: Callable
) -> void:
	_random.seed = 21
	_path = path
	_height_at = height_at
	_beds = beds
	_taken = taken


## `homes` are other buildings: where, which way they're turned, and half their size.
func fill(trees: Array[Vector2], fences: Array[Vector2], homes: Array[Array]) -> void:
	for home in homes:
		for i in 240:
			var beside := _beside(home[2], 0.30).rotated(-deg_to_rad(home[1]))
			_put("grass", home[0] + beside, 0.5, 1.0 if i % 7 else 1.7)
		for i in 4:
			_cluster(home[0] + _beside(home[2], 0.35).rotated(-deg_to_rad(home[1])), 5, 0.22)
	for i in _path.size() - 1:
		var length := _path[i].distance_to(_path[i + 1])
		var out := (_path[i + 1] - _path[i]).orthogonal().normalized()
		for n in int(length * 26.0):
			var at := _path[i].lerp(_path[i + 1], _random.randf())
			var side := 1.0 if _random.randf() < 0.5 else -1.0
			var off := PATH_EDGE + 0.05 + absf(_random.randfn(0.0, 0.32))
			_put("grass", at + out * side * off, 0.45, 0.85)
			if n % 11 == 0:
				_put("pebbles", at + out * side * _random.randf_range(0.42, 0.75), 0.8, 1.5, true)
			if n % 26 == 0:
				_cluster(at + out * side * (off + 0.35), _random.randi_range(3, 6), 0.26)
		for n in int(length * 1.5):
			var at := _path[i].lerp(_path[i + 1], (n + _random.randf()) / (length * 1.5))
			_put("path_stone", at + out * _random.randf_range(-0.36, 0.36), 0.7, 1.25, true)
	for i in 620:
		_put("grass", _beside(HOUSE_HALF, 0.30), 0.5, 1.0)
	for i in 60:
		_put("grass", _beside(HOUSE_HALF, 0.10), 1.3, 1.9)
	for i in 15:
		_cluster(_beside(HOUSE_HALF, 0.35), 5, 0.22)
	for tree in trees:
		for i in 110:
			var far := _random.randf_range(0.45, 1.5)
			_put("grass", tree + Vector2.from_angle(_random.randf() * TAU) * far, 0.5, 1.05)
		_cluster(tree + Vector2.from_angle(_random.randf() * TAU) * 1.2, 7, 0.35)
	for fence in fences:
		for i in 70:
			var near := Vector2(_random.randfn(0.0, 0.55), _random.randfn(0.0, 0.55))
			_put("grass", fence + near, 0.5, 1.3 if i % 9 == 0 else 0.95)
	for i in 260:
		var middle := Vector2.from_angle(_random.randf() * TAU) * _random.randf_range(4.0, 27.0)
		for n in _random.randi_range(6, 14):
			var off := Vector2(_random.randfn(0.0, 0.34), _random.randfn(0.0, 0.34))
			_put("grass", middle + off, 0.4, 0.8)
		if i % 15 == 0:
			_cluster(middle, 6, 0.4)
		if i % 7 == 0:
			_put("clover", middle + Vector2(0.4, 0.1), 0.8, 1.6)

	# Drifts of long grass, bushes and boulders, for the view from above.
	for i in 46:
		var middle := Vector2.from_angle(_random.randf() * TAU) * _random.randf_range(8.0, 40.0)
		var way := Vector2.from_angle(_random.randf() * TAU)
		for n in _random.randi_range(20, 46):
			var off := way * _random.randfn(0.0, 1.7) + way.orthogonal() * _random.randfn(0.0, 0.55)
			_put("tall_grass", middle + off, 0.7, 1.3)
	for i in 26:
		var at := Vector2.from_angle(_random.randf() * TAU) * _random.randf_range(9.0, 42.0)
		if at.distance_to(OPEN) > 6.0:
			_put("bush", at, 0.8, 1.9)
		if i % 2 == 0:
			_put(["rock", "rock_02"][i / 2 % 2], at + Vector2(1.7, 0.6), 0.7, 1.7)
	for tree in trees:
		for i in 170:
			var far := absf(_random.randfn(0.0, 1.7)) + 0.3
			_put(
				"fallen_leaf",
				tree + Vector2.from_angle(_random.randf() * TAU) * far,
				0.7,
				1.3,
				true
			)
	for i in 260:
		var anywhere := Vector2(_random.randf_range(-9.0, 9.0), _random.randf_range(-7.0, 11.0))
		_put("fallen_leaf", anywhere, 0.7, 1.2, true)
	# Mixed, so a season can show only some of them and leave no bare spots.
	for kind: String in spots:
		_shuffle(spots[kind])


func _shuffle(places: Array) -> void:
	for i in range(places.size() - 1, 0, -1):
		var j := _random.randi() % (i + 1)
		var kept: Transform3D = places[i]
		places[i] = places[j]
		places[j] = kept


func _beside(half: Vector2, spread: float) -> Vector2:
	var along := _random.randf_range(-1.0, 1.0)
	var side := 1.0 if _random.randf() < 0.5 else -1.0
	var off := absf(_random.randfn(0.0, spread))
	if _random.randf() < 0.5:
		return Vector2(along * half.x, side * (half.y + off))
	return Vector2(side * (half.x + off), along * half.y)


## A few flowers of one kind, close together.
func _cluster(middle: Vector2, count: int, spread: float) -> void:
	var kind: String = ["daisy", "poppy", "buttercup", "daisy"][_random.randi() % 4]
	for i in count:
		var off := Vector2(_random.randfn(0.0, spread), _random.randfn(0.0, spread))
		_put(kind, middle + off, 0.75, 1.2)


func _put(kind: String, at: Vector2, small: float, large: float, on_path := false) -> void:
	if absf(at.x) < HOUSE_HALF.x and absf(at.y) < HOUSE_HALF.y:
		return
	if _taken.call(at):
		return
	for bed in _beds:
		if bed.has_point(at):
			return
	if not on_path and _path_distance(at) < PATH_EDGE:
		return
	var turned := Basis(Vector3.UP, _random.randf() * TAU)
	turned = turned.scaled(Vector3.ONE * _random.randf_range(small, large))
	var place := Transform3D(turned, Vector3(at.x, _height_at.call(at), at.y))
	spots.get_or_add(kind, []).append(place)


func _path_distance(at: Vector2) -> float:
	var best := INF
	for i in _path.size() - 1:
		var near := Geometry2D.get_closest_point_to_segment(at, _path[i], _path[i + 1])
		best = minf(best, near.distance_to(at))
	return best
