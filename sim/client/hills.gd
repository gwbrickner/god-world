extends RefCounted
## The heights of the ground, from the sim's `ground` message. Everything that's drawn stands
## on `height_at`, and `mesh` is exactly that surface, so nothing floats or sinks. Flat until
## the message comes, and with an older sim.

## The sea is one flat depth in the message, which would give the island a coast of steps. So
## the ground runs down into it here instead: this deep for each metre from the island's edge.
const SHORE_SLOPE := 0.5
const SEA := -1.0
## Cells of sea around the sim's grid, for that slope.
const MARGIN := 2

## Goes up with every change of a height. A path that gets more worn is no reason to draw it all
## again.
var version := 0

var _size := 0  # cells along each side, with the margin
var _cell := 1.0
var _radius := 0.0
var _heights := PackedFloat32Array()  # in metres, one in the middle of each cell


func apply(body: Dictionary, island_radius: float) -> void:
	if "heights" in body:
		_cell = body["cell"]
		_radius = island_radius
		_size = int(body["size"]) + 2 * MARGIN
		_heights.resize(_size * _size)
		_heights.fill(SEA)
		for i: int in body["heights"].size():
			_set_height(i, body["heights"][i])
		for i in _heights.size():
			_heights[i] = maxf(_heights[i], _shore(i))
	var is_other := "heights" in body
	for one: Array in body.get("changed", []):
		is_other = _set_height(int(one[0]), one[1]) or is_other
	version += int(is_other)


func clear() -> void:
	_size = 0
	_heights.clear()
	version += 1


func is_flat() -> bool:
	return _heights.is_empty()


## In metres. Between the middles of four cells there are two triangles, as in the mesh.
func height_at(x: float, z: float) -> float:
	if is_flat():
		return 0.0
	var across := clampf(x / _cell + (_size - 1) / 2.0, 0.0, _size - 1.001)
	var along := clampf(z / _cell + (_size - 1) / 2.0, 0.0, _size - 1.001)
	var first := int(along) * _size + int(across)
	var u := fmod(across, 1.0)
	var v := fmod(along, 1.0)
	var right := _heights[first + 1]
	var below := _heights[first + _size]
	if u + v <= 1.0:
		var corner := _heights[first]
		return corner + (right - corner) * u + (below - corner) * v
	var opposite := _heights[first + _size + 1]
	return opposite + (below - opposite) * (1.0 - u) + (right - opposite) * (1.0 - v)


func mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(0)
	for i in _heights.size():
		var spot := _spot_of(i)
		tool.add_vertex(Vector3(spot.x, _heights[i], spot.y))
	for row in _size - 1:
		for column in _size - 1:
			var first := row * _size + column
			for corner: int in [0, 1, _size, 1, _size + 1, _size]:
				tool.add_index(first + corner)
	tool.generate_normals()
	return tool.commit()


## `cell` is the sim's number, and its height is in centimetres. Returns whether it's a new one.
func _set_height(cell: int, centimetres: float) -> bool:
	var inner := _size - 2 * MARGIN
	if inner <= 0 or cell >= inner * inner:
		return false
	var i := (cell / inner + MARGIN) * _size + cell % inner + MARGIN
	var before := _heights[i]
	_heights[i] = maxf(centimetres / 100.0, _shore(i))
	return _heights[i] != before


## How high the shore is outside the island. Inside it, as low as the sea, so the sim decides.
func _shore(i: int) -> float:
	var beyond := _spot_of(i).length() - _radius
	return SEA if beyond < 0.0 else maxf(-beyond * SHORE_SLOPE, SEA)


func _spot_of(i: int) -> Vector2:
	var half := (_size - 1) / 2.0
	return Vector2(i % _size - half, i / _size - half) * _cell
