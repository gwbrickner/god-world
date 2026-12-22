extends RefCounted
## The heights of the ground, from the sim's `ground` message. Everything that's drawn stands
## on `height_at`, and `mesh` is exactly that surface, so nothing floats or sinks. Flat until
## the message comes, and with an older sim.

## How high the sea is that the app draws.
const SEA_LEVEL := -0.6
## A place on the shore stands this much above it, and one with sand higher: that's thin, and
## has to lie on the ground.
const SHORE_PLACE := 0.01
const SAND_PLACE := 0.08

## The sea is one flat depth in the message, which would give the island a coast of steps. So
## here the ground runs down into it, this much for each metre from the island's edge. It's so
## little that the waterline lies a whole cell outside the island: then the sim's own heights
## can't bend it.
const SHORE_SLOPE := 0.2
const DEEPEST := -2.5
## Cells of sea around the sim's grid, for that slope.
const MARGIN := 5
## The mesh is this many times finer than the sim's grid.
const FINER := 2

## Around a place on the shore the ground lies just above the sea. Close to its waterline it
## slopes evenly on both sides, or the grid would show in the water's edge. Farther out it's
## steeper.
const BEACH := 1.6
const BEACH_SLOPE := 0.04
const BAY_SLOPE := 0.2
const BAY_BLEND := 4.0
## How much wider a bay gets for each metre outward, and how much more with each of them, so
## that the land beside it ends round.
const BAY_WIDENS := 0.3
const BAY_ROUNDS := 0.07
## Farther out than this is only sea.
const BAY_REACH := 24.0


## A place that has the sea in front of it: `out` is the way to the sea, `line` how far along it
## the water begins, and `half` half of how wide it is there.
class Bay:
	extends RefCounted
	var at := Vector2.ZERO
	var out := Vector2.ZERO
	var line := 0.0
	var half := 0.0
	var inland := 0.0  # how far the low ground reaches the other way


## Goes up with every change of a height. A path that gets more worn is no reason to draw it all
## again.
var version := 0

var _size := 0  # cells along each side, with the margin
var _cell := 1.0
var _radius := 0.0
var _sent := PackedFloat32Array()  # in metres, one in the middle of each cell
var _bays: Array[Bay] = []

## What's drawn, on a finer grid.
var _fine := PackedFloat32Array()
var _fine_size := 0
var _fine_cell := 1.0
var _corners := PackedInt32Array()


func apply(body: Dictionary, island_radius: float) -> void:
	if "heights" in body:
		_cell = body["cell"]
		_radius = island_radius
		_size = int(body["size"]) + 2 * MARGIN
		_sent.resize(_size * _size)
		for i in _sent.size():
			_sent[i] = _shore(i)
		for i: int in body["heights"].size():
			_set_height(i, body["heights"][i])
	var is_other := "heights" in body
	for one: Array in body.get("changed", []):
		is_other = _set_height(int(one[0]), one[1]) or is_other
	if is_other:
		_refine()


func clear() -> void:
	_size = 0
	_sent.clear()
	_fine.clear()
	version += 1


func is_flat() -> bool:
	return _fine.is_empty()


func set_bays(bays: Array[Bay]) -> void:
	if bays.is_empty() and _bays.is_empty():
		return
	_bays = bays
	if not _sent.is_empty():
		_refine()


## In metres. Between the points of the grid there are two triangles, as in the mesh.
func height_at(x: float, z: float) -> float:
	return 0.0 if is_flat() else _between(_fine, _fine_size, _fine_cell, x, z)


## The heights as a picture, a point for each one of the mesh, and how wide it reaches.
func picture() -> Image:
	if is_flat():
		return Image.create_from_data(
			2, 2, false, Image.FORMAT_RF, PackedFloat32Array([0, 0, 0, 0]).to_byte_array()
		)
	return Image.create_from_data(
		_fine_size, _fine_size, false, Image.FORMAT_RF, _fine.to_byte_array()
	)


func reach() -> float:
	return (_fine_size - 1) * _fine_cell


func mesh() -> ArrayMesh:
	var points := PackedVector3Array()
	points.resize(_fine.size())
	var half := (_fine_size - 1) / 2.0
	for i in _fine.size():
		points[i] = Vector3(
			(i % _fine_size - half) * _fine_cell, _fine[i], (i / _fine_size - half) * _fine_cell
		)
	var normals := PackedVector3Array()
	normals.resize(points.size())
	for i in _fine.size():
		var column := i % _fine_size
		var row := i / _fine_size
		var left := _fine[i - int(column > 0)]
		var right := _fine[i + int(column < _fine_size - 1)]
		var above := _fine[i - _fine_size * int(row > 0)]
		var below := _fine[i + _fine_size * int(row < _fine_size - 1)]
		normals[i] = Vector3(left - right, 2.0 * _fine_cell, above - below).normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = _corners_of_grid()
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return made


## Which points make up the triangles. That never changes, so it's worked out once.
func _corners_of_grid() -> PackedInt32Array:
	if _corners.is_empty():
		for row in _fine_size - 1:
			for column in _fine_size - 1:
				var i := row * _fine_size + column
				for corner: int in [0, 1, _fine_size, 1, _fine_size + 1, _fine_size]:
					_corners.append(i + corner)
	return _corners


func _refine() -> void:
	var fine_size := (_size - 1) * FINER + 1
	if fine_size != _fine_size:
		_fine_size = fine_size
		_corners.clear()
	_fine_cell = _cell / FINER
	_fine.resize(_fine_size * _fine_size)
	var half := (_fine_size - 1) / 2.0
	for i in _fine.size():
		var x := (i % _fine_size - half) * _fine_cell
		var z := (i / _fine_size - half) * _fine_cell
		_fine[i] = _between(_sent, _size, _cell, x, z)
	for bay in _bays:
		_cut(bay)
	version += 1


## Lowers the ground of one bay, blending into the hills around it.
func _cut(bay: Bay) -> void:
	var half := (_fine_size - 1) / 2.0
	var middle := Vector2i((bay.at / _fine_cell + Vector2(half, half)).round())
	var reach := ceili(BAY_REACH / _fine_cell)
	var room := Rect2i(middle - Vector2i(reach, reach), Vector2i(reach, reach) * 2)
	room = room.intersection(Rect2i(0, 0, _fine_size, _fine_size))
	for n in room.get_area():
		var column := room.position.x + n % room.size.x
		var row := room.position.y + n / room.size.x
		var i := row * _fine_size + column
		var way := Vector2(column - half, row - half) * _fine_cell - bay.at
		var along := way.dot(bay.out)
		var past := maxf(along - bay.line, 0.0)
		var wide := bay.half + past * BAY_WIDENS + past * past * BAY_ROUNDS
		var beyond := Vector2(
			maxf(absf(way.dot(bay.out.orthogonal())) - wide, 0.0), maxf(-along - bay.inland, 0.0)
		)
		var share := 1.0 - smoothstep(0.0, BAY_BLEND, beyond.length())
		if share <= 0.0:
			continue
		var up := clampf(bay.line - along, -BEACH, BEACH) * BEACH_SLOPE
		var low := maxf(SEA_LEVEL + up - maxf(past - BEACH, 0.0) * BAY_SLOPE, DEEPEST)
		_fine[i] = minf(_fine[i], lerpf(_fine[i], low, share))


static func _between(grid: PackedFloat32Array, size: int, cell: float, x: float, z: float) -> float:
	var across := clampf(x / cell + (size - 1) / 2.0, 0.0, size - 1.001)
	var along := clampf(z / cell + (size - 1) / 2.0, 0.0, size - 1.001)
	var first := int(along) * size + int(across)
	var u := fmod(across, 1.0)
	var v := fmod(along, 1.0)
	var right := grid[first + 1]
	var below := grid[first + size]
	if u + v <= 1.0:
		var corner := grid[first]
		return corner + (right - corner) * u + (below - corner) * v
	var opposite := grid[first + size + 1]
	return opposite + (below - opposite) * (1.0 - u) + (right - opposite) * (1.0 - v)


## `cell` is the sim's number, and its height is in centimetres. Returns whether it's a new one.
func _set_height(cell: int, centimetres: float) -> bool:
	var inner := _size - 2 * MARGIN
	if inner <= 0 or cell >= inner * inner:
		return false
	var i := (cell / inner + MARGIN) * _size + cell % inner + MARGIN
	var is_outside := _spot_of(i).length() >= _radius
	var before := _sent[i]
	_sent[i] = _shore(i) if is_outside else centimetres / 100.0
	return _sent[i] != before


## How high the ground is outside the island.
func _shore(i: int) -> float:
	return maxf((_radius - _spot_of(i).length()) * SHORE_SLOPE, DEEPEST)


func _spot_of(i: int) -> Vector2:
	var half := (_size - 1) / 2.0
	return Vector2(i % _size - half, i / _size - half) * _cell
