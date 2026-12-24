extends RefCounted
## The heights of the ground, from the sim's `ground` message. Everything that's drawn stands
## on `height_at`, and `mesh` is exactly that surface, so nothing floats or sinks. Flat until
## the message comes, and with an older sim. It also knows which ground inland is under water,
## and digs the beds of the streams.

const Streams := preload("res://client/look/streams.gd")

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
## A jetty keeps its water when the tide is out: so deep, and to either side of its middle.
const DEEP := 0.85
const DEEP_HALF := 1.5
## How much wider a bay gets for each metre outward, and how much more with each of them, so
## that the land beside it ends round.
const BAY_WIDENS := 0.3
const BAY_ROUNDS := 0.07
## Farther out than this is only sea.
const BAY_REACH := 24.0

## So many points around the middle of a stream's cell the bed can reach, and so close to a stream
## the land has to change, in metres, for its bed to be another.
const BED_REACH := 8
const BED_ROOM := 4.0


## A place that has the sea in front of it: `out` is the way to the sea, `line` how far along it
## the water begins, and `half` half of how wide it is there.
class Bay:
	extends RefCounted
	var at := Vector2.ZERO
	var out := Vector2.ZERO
	var line := 0.0
	var half := 0.0
	var inland := 0.0  # how far the low ground reaches the other way
	var is_deep := false  # a jetty


## Goes up with every change of a height. A path that gets more worn is no reason to draw it all
## again.
var version := 0

## Goes up when a part of the land has come to rest at new heights, and where that was.
var settled := 0
var settled_at := Rect2()

## The streams with their beds, or null without any, and their cells: number of the sim's -> true.
var streams: Streams
var stream_cells := {}

## Goes up when other cells are a stream or flooded.
var water_version := 0

## Where the land is moving right now. Empty when it isn't.
var moving := Rect2()

var _size := 0  # cells along each side, with the margin
var _cell := 1.0
var _radius := 0.0
var _sent := PackedFloat32Array()  # in metres, one in the middle of each cell
var _bays: Array[Bay] = []
var _floors: Array[Rect2] = []  # under buildings
var _flooded := {}  # number of a cell of the sim's -> true

## What's drawn, on a finer grid.
var _fine := PackedFloat32Array()
var _fine_size := 0
var _fine_cell := 1.0
var _corners := PackedInt32Array()

## The points that are on their way: where each began and where it goes, for so many seconds.
var _from: Dictionary[int, float] = {}
var _to: Dictionary[int, float] = {}
var _takes := 0.0
var _gone := 0.0


## Changes take `seconds`, so that a hill rises softly.
func apply(body: Dictionary, island_radius: float, seconds := 0.0) -> void:
	if "heights" in body:
		_cell = body["cell"]
		_radius = island_radius
		_size = int(body["size"]) + 2 * MARGIN
		_sent.resize(_size * _size)
		for i in _sent.size():
			_sent[i] = _shore(i)
		for i: int in body["heights"].size():
			_set_height(i, body["heights"][i])
		_set_water(body.get("water", []), body.get("streams", []))
		_refine()
	var changed: Array[int] = []
	for one: Array in body.get("changed", []):
		if _set_height(int(one[0]), one[1]):
			changed.append(_inner_to_sent(int(one[0])))
	var beds := _change_water(body.get("changed", []), body.get("streams", []), changed)
	if not changed.is_empty() or not beds.is_empty():
		_set_off(changed, seconds, beds)


## The land goes on toward its new heights. Returns whether anything has moved.
func go(seconds: float) -> bool:
	if _to.is_empty():
		return false
	_gone += seconds
	var share := 1.0 if _gone >= _takes else _gone / _takes
	for i in _to:
		_fine[i] = lerpf(_from[i], _to[i], share)
	if share == 1.0:
		_from.clear()
		_to.clear()
		settled_at = moving
		settled += 1
		moving = Rect2()
	return true


## All of the water, as the sim's numbers. The sea around the island isn't water inland.
func _set_water(wet: Array, running: Array) -> void:
	var is_inland := func(cell: int) -> bool: return _middle_of(cell).length() < _radius
	stream_cells = {}
	_flooded = {}
	for cell: int in running:
		if is_inland.call(cell):
			stream_cells[cell] = true
	for cell: int in wet:
		if cell not in stream_cells and is_inland.call(cell):
			_flooded[cell] = true
	water_version += 1


## Some of the cells, as in a message's `changed`. `running` says which of them are a stream now,
## and `moved` which got another height. Returns the points whose bed is another now.
func _change_water(changed: Array, running: Array, moved: Array[int]) -> Array[int]:
	var before := stream_cells.duplicate()
	var flooded_before := _flooded.duplicate()
	var runs := {}
	for cell: int in running:
		runs[cell] = true
	for one: Array in changed:
		var cell := int(one[0])
		stream_cells.erase(cell)
		_flooded.erase(cell)
		if one[3] and _middle_of(cell).length() < _radius:
			(stream_cells if cell in runs else _flooded)[cell] = true
	if stream_cells != before or _flooded != flooded_before:
		water_version += 1
	var is_beside := func(i: int) -> bool:
		return streams != null and streams.off(_spot_of(i)) < BED_ROOM
	if stream_cells == before and not moved.any(is_beside):
		return []
	_lay_streams()
	var beds := {}
	for cell: int in before.merged(stream_cells):
		var i := _inner_to_sent(cell)
		var middle := Vector2i(i % _size, i / _size) * FINER
		for row in range(maxi(middle.y - BED_REACH, 0), mini(middle.y + BED_REACH, _fine_size)):
			for column in range(
				maxi(middle.x - BED_REACH, 0), mini(middle.x + BED_REACH, _fine_size)
			):
				beds[row * _fine_size + column] = true
	var found: Array[int] = []
	found.assign(beds.keys())
	return found


func _lay_streams() -> void:
	streams = null
	if stream_cells.is_empty():
		return
	var middles: Array[Vector2] = []
	for cell_number: int in stream_cells:
		middles.append(_middle_of(cell_number))
	var before_digging := func(x: float, z: float) -> float: return _natural(Vector2(x, z))
	streams = Streams.new(middles, _cell, before_digging, _radius)


## The middles of the flooded cells.
func flooded() -> Array[Vector2]:
	var found: Array[Vector2] = []
	for cell: int in _flooded:
		found.append(_middle_of(cell))
	return found


## How wide a cell of the sim's is, in metres.
func cell() -> float:
	return _cell


## How far it is to the water of a stream, below 0 in it. INF when there's none near.
func off_stream(at: Vector2) -> float:
	return streams.off(at) if streams != null else INF


## How high the water of a stream lies there, or NAN beside it.
func stream_level(at: Vector2) -> float:
	var level := NAN
	if off_stream(at) >= 0.0:
		return level
	var closest := INF
	for line in streams.lines:
		for point in line.points:
			var away := at.distance_squared_to(Vector2(point.x, point.z))
			if away < closest:
				closest = away
				level = point.y
	return level


## Whether a stream runs through that ground, or right beside it.
func has_stream_in(ground: Rect2) -> bool:
	if streams == null:
		return false
	var room := ground.grow(_cell / 2.0)
	return stream_cells.keys().any(func(one: int) -> bool: return room.has_point(_middle_of(one)))


## Whether somebody there stands in water.
func is_wet(at: Vector2) -> bool:
	if off_stream(at) < 0.0:
		return true
	var inner := _size - 2 * MARGIN
	var place := Vector2i((at / _cell + Vector2.ONE * inner / 2.0).floor())
	return not _flooded.is_empty() and place.y * inner + place.x in _flooded


## How high the ground is where it's going to be, without the beds.
func _natural(spot: Vector2) -> float:
	var height := _between(_sent, _size, _cell, spot.x, spot.y)
	for bay in _bays:
		height = _cut_at(bay, spot, height)
	return height


## The same with level ground under every building.
func _natural_or_floor(spot: Vector2) -> float:
	for floor_under in _floors:
		if _is_on(floor_under, spot):
			return _natural(floor_under.get_center())
	return _natural(spot)


## The ground is only known at the points of the finer grid, and hangs from one to the next. So a
## floor has every point around whatever square its building stands in.
func _is_on(floor_under: Rect2, spot: Vector2) -> bool:
	var off := (spot - floor_under.get_center()).abs()
	var half := floor_under.size / 2.0 + Vector2.ONE * _fine_cell
	return off.x < half.x and off.y < half.y


func _points_of(floor_under: Rect2) -> Array[int]:
	var found: Array[int] = []
	var half := (_fine_size - 1) / 2.0
	var first := ((floor_under.position / _fine_cell).floor() + Vector2(half, half)).floor()
	var last := ((floor_under.end / _fine_cell).ceil() + Vector2(half, half)).ceil()
	for row in range(maxi(int(first.y) - 1, 0), mini(int(last.y) + 2, _fine_size)):
		for column in range(maxi(int(first.x) - 1, 0), mini(int(last.x) + 2, _fine_size)):
			if _is_on(floor_under, Vector2(column - half, row - half) * _fine_cell):
				found.append(row * _fine_size + column)
	return found


## The sim's own points are two metres apart. Two buildings beside each other share some, and can't
## both be level with them. Here every building has level ground up to its corners (#716), at the
## height of its middle. Only what's under a new or a former one changes. `is_drawn` is false while
## nobody has seen this land yet.
func set_floors(floors: Array[Rect2], is_drawn := true) -> void:
	if floors == _floors:
		return
	var before := _floors
	_floors = floors
	if is_flat():
		return
	var points := {}
	for one: Rect2 in before + floors:
		if one not in before or one not in floors:
			for i in _points_of(one):
				points[i] = true
	var changed: Array[int] = []
	changed.assign(points.keys())
	if not is_drawn:
		var half := (_fine_size - 1) / 2.0
		for i in changed:
			var spot := Vector2(i % _fine_size - half, i / _fine_size - half) * _fine_cell
			var height := _natural_or_floor(spot)
			_fine[i] = streams.dug(spot, height) if streams != null else height
		return
	_set_off([], maxf(_takes - _gone, 0.0) if moving.has_area() else 0.0, changed)


## Only the points around these cells of the sim's grid, and `more` of the points. Those that were
## on their way already go on from where they are.
func _set_off(cells: Array[int], seconds: float, more: Array[int] = []) -> void:
	var half := (_fine_size - 1) / 2.0
	for i in cells:
		var middle := Vector2i(i % _size, i / _size) * FINER
		for row in range(maxi(middle.y - FINER, 0), mini(middle.y + FINER, _fine_size - 1) + 1):
			for column in range(
				maxi(middle.x - FINER, 0), mini(middle.x + FINER, _fine_size - 1) + 1
			):
				_to[row * _fine_size + column] = 0.0
	for i in more:
		_to[i] = 0.0
	for floor_under in _floors:  # when its middle moves, all of it does
		var middle := Vector2i((floor_under.get_center() / _fine_cell).round())
		if (middle.y + int(half)) * _fine_size + middle.x + int(half) in _to:
			for i in _points_of(floor_under):
				_to[i] = 0.0
	for i in _to:
		var spot := Vector2(i % _fine_size - half, i / _fine_size - half) * _fine_cell
		var height := _natural_or_floor(spot)
		_from[i] = _fine[i]
		_to[i] = streams.dug(spot, height) if streams != null else height
		var point := Rect2(spot, Vector2.ZERO).grow(_fine_cell)
		moving = moving.merge(point) if moving.has_area() else point
	_takes = seconds
	_gone = 0.0
	if seconds <= 0.0:
		go(0.0)


func clear() -> void:
	_size = 0
	_sent.clear()
	_fine.clear()
	streams = null
	stream_cells = {}
	_flooded = {}
	water_version += 1
	version += 1


func is_flat() -> bool:
	return _fine.is_empty()


func set_bays(bays: Array[Bay]) -> void:
	if _is_same(bays, _bays):
		return
	_bays = bays
	if not _sent.is_empty():
		_refine()


static func _is_same(some: Array[Bay], others: Array[Bay]) -> bool:
	if some.size() != others.size():
		return false
	for i in some.size():
		for key: String in ["at", "out", "line", "half", "inland", "is_deep"]:
			if some[i].get(key) != others[i].get(key):
				return false
	return true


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


func radius() -> float:
	return _radius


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
	for floor_under in _floors:
		for i in _points_of(floor_under):
			_fine[i] = _natural(floor_under.get_center())
	_lay_streams()
	if streams != null:
		for i in _fine.size():
			var spot := Vector2(i % _fine_size - half, i / _fine_size - half) * _fine_cell
			_fine[i] = streams.dug(spot, _fine[i])
	_from.clear()
	_to.clear()
	moving = Rect2()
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
		_fine[i] = _cut_at(bay, Vector2(column - half, row - half) * _fine_cell, _fine[i])


## The height there with the bay in it.
static func _cut_at(bay: Bay, spot: Vector2, height: float) -> float:
	var way := spot - bay.at
	var along := way.dot(bay.out)
	var past := maxf(along - bay.line, 0.0)
	var wide := bay.half + past * BAY_WIDENS + past * past * BAY_ROUNDS
	var beyond := Vector2(
		maxf(absf(way.dot(bay.out.orthogonal())) - wide, 0.0), maxf(-along - bay.inland, 0.0)
	)
	var share := 1.0 - smoothstep(0.0, BAY_BLEND, beyond.length())
	if share <= 0.0 or way.length() > BAY_REACH * sqrt(2.0):
		return height
	var up := clampf(bay.line - along, -BEACH, BEACH) * BEACH_SLOPE
	var low := maxf(SEA_LEVEL + up - maxf(past - BEACH, 0.0) * BAY_SLOPE, DEEPEST)
	if bay.is_deep:
		var beside := absf(way.dot(bay.out.orthogonal()))
		var dug := 1.0 - smoothstep(DEEP_HALF, DEEP_HALF + 1.6, beside)
		low = minf(low, lerpf(low, SEA_LEVEL - DEEP, dug * smoothstep(0.2, 1.4, past)))
	return minf(height, lerpf(height, low, share))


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


func _inner_to_sent(cell: int) -> int:
	var inner := _size - 2 * MARGIN
	return (cell / inner + MARGIN) * _size + cell % inner + MARGIN


## `cell` is the sim's number, and its height is in centimetres. Returns whether it's a new one.
func _set_height(cell: int, centimetres: float) -> bool:
	var inner := _size - 2 * MARGIN
	if inner <= 0 or cell >= inner * inner:
		return false
	var i := _inner_to_sent(cell)
	var is_outside := _spot_of(i).length() >= _radius
	var before := _sent[i]
	_sent[i] = _shore(i) if is_outside else centimetres / 100.0
	return _sent[i] != before


## How high the ground is outside the island.
func _shore(i: int) -> float:
	return maxf((_radius - _spot_of(i).length()) * SHORE_SLOPE, DEEPEST)


## Of a cell by the sim's number.
func _middle_of(cell: int) -> Vector2:
	return _spot_of(_inner_to_sent(cell))


func _spot_of(i: int) -> Vector2:
	var half := (_size - 1) / 2.0
	return Vector2(i % _size - half, i / _size - half) * _cell
