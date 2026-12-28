extends RefCounted
## How trodden the ground is, from the sim's `ground` message, and the texture that the ground
## shader reads: red is how worn the grass is, green how dark it is beside a wall. So paths
## appear where people walk, and nobody draws them.

## How wide a point of the texture is, in metres.
const POINT := 0.5
## All the way to bare earth in the shader, for a cell as trodden as it gets.
const MOST := 0.9
## Beside a wall: how far the shade reaches, how far the bare earth, and how bare it is.
const SHADE := 1.5
const YARD := 0.8
const YARD_WORN := 0.42
## Under a tree it's only half as dark as beside a wall.
const UNDER_TREE := 0.5
const TREE_SHADE := 0.5

## Goes up with every change.
var version := 0

var _size := 0
var _cell := 2.0
var _trodden := PackedByteArray()
var _buildings: Array[Rect2] = []
var _trees: Array[Vector2] = []


func apply(body: Dictionary) -> void:
	var is_other := "trodden" in body
	if is_other:
		_size = int(body["size"])
		_cell = body["cell"]
		_trodden.resize(_size * _size)
		_trodden.fill(0)
		for i: int in body["trodden"].size():
			_trodden[i] = int(body["trodden"][i])
	for one: Array in body.get("changed", []):
		var i := int(one[0])
		if i < _trodden.size() and _trodden[i] != int(one[2]):
			_trodden[i] = int(one[2])
			is_other = true
	if is_other:  # only the heights are no reason to mark the paths again
		version += 1


func clear() -> void:
	_size = 0
	_trodden.clear()
	version += 1


## Where trees stand: moss and shade are under them.
func set_trees(trees: Array[Vector2]) -> void:
	if trees != _trees:
		_trees = trees
		version += 1


## The footprints of everything with walls.
func set_buildings(buildings: Array[Rect2]) -> void:
	if buildings != _buildings:
		_buildings = buildings
		version += 1


## From 0 to 1, as the shader shows it. 0.5 is a path.
func worn_at(x: float, z: float) -> float:
	var worn := 0.0
	if _size > 0:
		var column := floori(x / _cell + _size / 2.0)
		var row := floori(z / _cell + _size / 2.0)
		if column >= 0 and row >= 0 and column < _size and row < _size:
			worn = _trodden[row * _size + column] / 255.0 * MOST
	return worn


## Every cell of the sim's that's more worn than this.
func cells_above(most: float) -> Array[Rect2]:
	var found: Array[Rect2] = []
	var least := most / MOST * 255.0
	for i in _trodden.size():
		if _trodden[i] > least:
			var corner := Vector2(i % _size - _size / 2.0, i / _size - _size / 2.0) * _cell
			found.append(Rect2(corner, Vector2(_cell, _cell)))
	return found


## How worn it is there, from 0 to 1.
func at(spot: Vector2) -> float:
	var cell := Vector2i((spot / _cell + Vector2.ONE * _size / 2.0).floor())
	if not Rect2i(0, 0, _size, _size).has_point(cell):
		return 0.0
	return _trodden[cell.y * _size + cell.x] / 255.0 * MOST


## How wide the texture reaches, in metres.
func reach() -> float:
	return _size * _cell if _size > 0 else 120.0


## How many points the texture has to a side: a path is as sharp on a big island.
func _points() -> int:
	return roundi(reach() / POINT)


func texture() -> ImageTexture:
	var wide := _points()
	var red := PackedByteArray()
	if _size > 0:
		var image := Image.create_from_data(_size, _size, false, Image.FORMAT_L8, _trodden)
		image.resize(wide, wide, Image.INTERPOLATE_CUBIC)
		red = image.get_data()
	else:
		red.resize(wide * wide)
	var marks := PackedByteArray()
	marks.resize(wide * wide * 2)
	for i in red.size():
		marks[i * 2] = int(red[i] * MOST)
	for building in _buildings:
		_mark(building, marks)
	for tree in _trees:
		_mark(Rect2(tree, Vector2.ZERO).grow(UNDER_TREE), marks, TREE_SHADE, 0.0)
	return ImageTexture.create_from_image(
		Image.create_from_data(wide, wide, false, Image.FORMAT_RG8, marks)
	)


func _mark(building: Rect2, marks: PackedByteArray, most := 1.0, yard := YARD_WORN) -> void:
	var wide := _points()
	var metres := reach() / wide
	var half := building.size / 2.0
	var middle := building.get_center()
	var room := building.grow(SHADE)
	var low := Vector2i((room.position / metres).floor()) + Vector2i(wide, wide) / 2
	var high := Vector2i((room.end / metres).ceil()) + Vector2i(wide, wide) / 2
	for row in range(maxi(low.y, 0), mini(high.y, wide)):
		for column in range(maxi(low.x, 0), mini(high.x, wide)):
			var spot := (
				(Vector2(column, row) + Vector2(0.5, 0.5) - Vector2(wide, wide) / 2.0) * metres
			)
			var out := (spot - middle).abs() - half
			var off := out.max(Vector2.ZERO).length() + minf(maxf(out.x, out.y), 0.0)
			var i := (row * wide + column) * 2
			var worn := yard * (1.0 - smoothstep(0.1, YARD, off))
			marks[i] = maxi(marks[i], int(worn * 255.0))
			marks[i + 1] = maxi(
				marks[i + 1], int(most * (1.0 - smoothstep(-0.2, SHADE, off)) * 255.0)
			)
