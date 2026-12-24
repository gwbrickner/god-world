extends RefCounted
## The floor of a wood. Where trees stand close, the ground is brown with old leaves, with moss and
## spots of light, and between the trunks lie logs, stones and twigs. A tree on its own has none
## of that.
##   floor.show_trees(where_they_stand, 240.0)
##   materials.mark_wood(floor.picture(), floor.reach())
##   for thing: Array in floor.things_in(Rect2(-14, 0, 14, 14)):  # [model, where, turn, size]

## The map of how close they stand: metres for each cell, and how far a tree counts.
const CELL := 2.0
const NEAR := 7.0
## A tree is worth 1 where it stands, and less farther off. With so much it begins to be a wood, and
## with so much it's one: four or five trees around.
const OPEN := 1.35
const CLOSE := 2.5
## There's room for one thing in every square this wide.
const ROOM := 2.6
## What lies there: of a hundred squares so many, and from how close a wood on.
const THINGS := [
	["windflowers", 30, 0.45, Vector2(0.9, 1.5)],
	["fern", 16, 0.35, Vector2(1.1, 1.8)],
	["twigs", 14, 0.40, Vector2(0.8, 1.2)],
	["moss", 12, 0.50, Vector2(1.2, 2.0)],
	["mossy_stone", 5, 0.50, Vector2(0.7, 1.4)],
	["mossy_log", 4, 0.75, Vector2(0.85, 1.15)],
]
## Windflowers stand in groups.
const IN_A_GROUP := 5
const GROUP_WIDE := 0.55
## Between trunks and what's so big, in metres.
const FROM_TRUNK := {"mossy_log": 1.5, "mossy_stone": 0.9}

var _wide := 0  # cells to a side
var _close := PackedFloat32Array()
var _known := {}  # where trees stand
var _trees := {}  # cell -> those in it


## All the trees, on a square that's `reach` metres wide around the middle. Returns those that have
## come or gone. Farther than NEAR from them everything is as before.
func show_trees(trees: Array[Vector2], reach: float) -> Array[Vector2]:
	var different: Array[Vector2] = []
	if _wide != ceili(reach / CELL):
		_wide = ceili(reach / CELL)
		_close.resize(_wide * _wide)
		_close.fill(0.0)
		different.assign(_known.keys())
		_known.clear()
		_trees.clear()
	var now := {}
	for tree in trees:
		now[tree] = true
		if tree not in _known:
			_trees.get_or_add(_cell_of(tree), []).append(tree)
			_count(tree, 1.0)
			different.append(tree)
	for tree: Vector2 in _known:
		if tree not in now:
			_trees[_cell_of(tree)].erase(tree)
			_count(tree, -1.0)
			different.append(tree)
	_known = now
	return different


func _count(tree: Vector2, sign_of_it: float) -> void:
	var far := ceili(NEAR / CELL)
	var own := _cell_of(tree)
	for row in range(maxi(own.y - far, 0), mini(own.y + far + 1, _wide)):
		for column in range(maxi(own.x - far, 0), mini(own.x + far + 1, _wide)):
			var off := _middle_of(Vector2i(column, row)).distance_squared_to(tree)
			var worth := 1.0 - off / (NEAR * NEAR)
			if worth > 0.0:
				_close[row * _wide + column] += worth * worth * sign_of_it


func reach() -> float:
	return _wide * CELL


## From 0, open land, to 1, the middle of a wood.
func wood_at(at: Vector2) -> float:
	var cell := _cell_of(at)
	if not Rect2i(0, 0, _wide, _wide).has_point(cell):
		return 0.0
	return smoothstep(OPEN, CLOSE, _close[cell.y * _wide + cell.x])


## Whether there's any wood in this part of the island.
func has_wood(area: Rect2) -> bool:
	var low := _cell_of(area.position).clampi(0, _wide - 1)
	var high := _cell_of(area.end).clampi(0, _wide - 1)
	for row in range(low.y, high.y + 1):
		for column in range(low.x, high.x + 1):
			if _wide > 0 and _close[row * _wide + column] > OPEN:
				return true
	return false


## The same for the shaders, a point for each cell.
func picture() -> ImageTexture:
	var points := PackedByteArray()
	points.resize(maxi(_wide * _wide, 1))
	for i in _close.size():
		if _close[i] > OPEN:
			points[i] = int(smoothstep(OPEN, CLOSE, _close[i]) * 255.0)
	var wide := maxi(_wide, 1)
	return ImageTexture.create_from_image(
		Image.create_from_data(wide, wide, false, Image.FORMAT_L8, points)
	)


## What lies in this part of the island, as [model, where, turn, size]. Every square of the land has
## its own luck, so when a tree falls, only what's around it changes.
func things_in(area: Rect2, world := "") -> Array:
	var found := []
	var first := Vector2i((area.position / ROOM).ceil())
	var last := Vector2i((area.end / ROOM).ceil())
	for y in range(first.y, last.y):
		for x in range(first.x, last.x):
			var wood := wood_at(Vector2(x, y) * ROOM)
			if wood > 0.0:
				found.append_array(_things_at(Vector2i(x, y), wood, world))
	return found


func _things_at(square: Vector2i, wood: float, world: String) -> Array:
	var random := RandomNumberGenerator.new()
	random.seed = ("floor%s%s" % [world, square]).hash()
	var luck := random.randf() * 100.0
	var at := Vector2(square) * ROOM
	at += Vector2(random.randf_range(-0.45, 0.45), random.randf_range(-0.45, 0.45)) * ROOM
	for kind: Array in THINGS:
		luck -= kind[1]
		if luck >= 0.0:
			continue
		if wood < kind[2] or _is_by_a_trunk(at, FROM_TRUNK.get(kind[0], 0.0)):
			return []
		var found := []
		for i in IN_A_GROUP if kind[0] == "windflowers" else 1:
			var off := Vector2(random.randfn(0.0, GROUP_WIDE), random.randfn(0.0, GROUP_WIDE))
			var size := random.randf_range(kind[3].x, kind[3].y)
			found.append([kind[0], at + (off if i else Vector2.ZERO), random.randf() * TAU, size])
		return found
	return []


func _is_by_a_trunk(at: Vector2, room: float) -> bool:
	if room == 0.0:
		return false
	var low := _cell_of(at - Vector2.ONE * room)
	var high := _cell_of(at + Vector2.ONE * room)
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			for tree: Vector2 in _trees.get(Vector2i(x, y), []):
				if tree.distance_to(at) < room:
					return true
	return false


func _cell_of(at: Vector2) -> Vector2i:
	return Vector2i(((at + Vector2.ONE * reach() / 2.0) / CELL).floor())


func _middle_of(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * CELL - Vector2.ONE * reach() / 2.0
