extends Node3D
## Draws a flood: still brown water over the low land. The sim says at once that all of it is wet,
## and at once that it's dry again. Here it rises and falls over some hours.
##
##   add_child(flood)
##   flood.show_flood(cells, 2.0, height_at, at_once)  # the wet cells' middles. None when it's over
##   flood.pass_time(minutes, delta)  # with every frame: minutes of the game, and real seconds
##   flood.recolor()              # the season has changed
##
## `height_at` is the ground as it's drawn: height_at.call(x, z). `at_once` is for somebody who
## has only just come and finds it there.

## Minutes of the game that it takes to rise or to fall, and the least it takes on the clock on
## the wall, so nothing jumps when time runs fast.
const Palette := preload("res://client/look/palette.gd")
const ModelSet := preload("res://client/look/model_set.gd")

const RISES_IN := 180.0
const FALLS_IN := 300.0
const LEAST_SECONDS := 4.0
## How deep it gets, in metres. The tips of the grass still look out, and the smallest children
## can wade through it.
const DEEP := 0.21
## How far it goes down until nothing is left, even in the deepest hollow.
const DROP := 0.25
## How far under the ground the surface goes where nothing is wet.
const UNDER := 0.55
## It fills up hollows by this much more, and hides bumps by this much less.
const FILLS := 0.04
const LEVELS := 0.20
## How far around it looks for how high the land is, in metres.
const AROUND := 3
## Metres from the wet cells where nothing is left.
const MARGIN := 3
## A twig or some leaves for every so many square metres.
const ONE_FLOATS_IN := 26.0
const FLOATS: Array[String] = ["fallen_branch", "leaf_drift"]

var _palette: Palette
var _models: ModelSet
var _paint := ShaderMaterial.new()
var _sheet := MeshInstance3D.new()
var _floating: Array[MultiMeshInstance3D] = []
## For each of them: where its places are, with the surface when it's highest in y, and the ground.
var _places: Array[Array] = []
var _risen := 0.0
var _rises := false


func _init(palette: Palette, models: ModelSet) -> void:
	_palette = palette
	_models = models
	_paint.shader = load("res://client/look/shaders/flood.gdshader")
	_paint.set_shader_parameter("drop", DROP)
	_sheet.material_override = _paint
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sheet)
	recolor()
	_show_risen()


func recolor() -> void:
	# The brown of clay that the rain has washed out, not the grey that mud and blue make.
	var earth := _palette.color("path-dark").lerp(_palette.color("timber"), 0.42)
	_paint.set_shader_parameter("shallow", _palette.color("path-dark").lerp(earth, 0.35))
	_paint.set_shader_parameter("deep", earth)
	_paint.set_shader_parameter("foam", _palette.color("path-light"))


## How far it has risen, from 0 to 1.
func risen() -> float:
	return _risen


func show_flood(
	cells: Array[Vector2], cell: float, height_at: Callable, at_once := false
) -> void:
	_rises = not cells.is_empty()
	if _rises:
		_lay(cells, cell, height_at)
	if at_once:
		_risen = 1.0 if _rises else 0.0
	_show_risen()


func pass_time(minutes: float, seconds: float) -> void:
	if _sheet.mesh == null or _risen == float(_rises):
		return
	var share := minf(minutes / (RISES_IN if _rises else FALLS_IN), seconds / LEAST_SECONDS)
	_risen = move_toward(_risen, float(_rises), share)
	_show_risen()


func _show_risen() -> void:
	visible = _risen > 0.0
	if not visible and not _rises:
		_sheet.mesh = null
		_clear_floating()
	_paint.set_shader_parameter("risen", _risen)
	for k in _floating.size():
		for i in _places[k].size():
			var place: Array = _places[k][i]
			var at: Transform3D = place[0]
			# Left lying where the water leaves it.
			at.origin.y = maxf(at.origin.y - (1.0 - _risen) * DROP, place[1])
			if at.origin.y - place[1] < 0.02:
				at.basis = at.basis.scaled(Vector3.ONE * 0.001)
			_floating[k].multimesh.set_instance_transform(i, at)


## The surface is the ground, evened out, and a little higher: the land isn't level, and water that
## was would stand like a wall at the beach. It has the same points as the ground.
func _lay(cells: Array[Vector2], cell: float, height_at: Callable) -> void:
	var low := cells[0]
	var high := cells[0]
	for at in cells:
		low = low.min(at)
		high = high.max(at)
	var edge := cell / 2.0 + MARGIN
	var from := Vector2i((low - Vector2.ONE * edge).floor())
	var size := Vector2i((high + Vector2.ONE * edge).ceil()) - from + Vector2i.ONE
	var ground := PackedFloat32Array()
	var wet := PackedFloat32Array()
	ground.resize(size.x * size.y)
	wet.resize(size.x * size.y)
	for at in cells:
		var corner := Vector2i((at - Vector2.ONE * cell / 2.0).round()) - from
		for z in int(cell) + 1:
			for x in int(cell) + 1:
				wet[(corner.y + z) * size.x + corner.x + x] = 1.0
	var near := _spread(wet, size, MARGIN)
	for i in ground.size():
		if near[i] > 0.0:
			@warning_ignore("integer_division")
			ground[i] = height_at.call(from.x + i % size.x, from.y + i / size.x)
	var level := _spread(_times(ground, near), size, AROUND)
	var share := _spread(near, size, AROUND)
	var soft := _spread(wet, size, 1)
	var depths := PackedFloat32Array()
	depths.resize(ground.size())
	for i in ground.size():
		var more := clampf(level[i] / maxf(share[i], 0.001) - ground[i], -LEVELS, FILLS)
		depths[i] = DEEP + more - (1.0 - smoothstep(0.2, 0.9, soft[i])) * UNDER
	_sheet.mesh = _mesh(from, size, ground, depths, near)
	_set_afloat(from, size, ground, depths)


func _mesh(
	from: Vector2i,
	size: Vector2i,
	ground: PackedFloat32Array,
	depths: PackedFloat32Array,
	near: PackedFloat32Array
) -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var numbers := {}
	for z in size.y - 1:
		for x in size.x - 1:
			var i := z * size.x + x
			var corners: Array[int] = [i, i + 1, i + size.x, i + size.x + 1]
			if corners.any(func(c: int) -> bool: return near[c] <= 0.0):
				continue
			if corners.all(func(c: int) -> bool: return depths[c] < -0.12):
				continue
			for c in corners:
				if c not in numbers:
					numbers[c] = numbers.size()
					tool.set_uv(Vector2(depths[c], 0.0))
					tool.set_normal(Vector3.UP)
					@warning_ignore("integer_division")
					var row := c / size.x
					var at := Vector3(from.x + c % size.x, ground[c] + depths[c], from.y + row)
					tool.add_vertex(at)
			for c: int in [0, 1, 2, 1, 3, 2]:
				tool.add_index(numbers[corners[c]])
	return tool.commit()


func _set_afloat(
	from: Vector2i, size: Vector2i, ground: PackedFloat32Array, depths: PackedFloat32Array
) -> void:
	_clear_floating()
	var random := RandomNumberGenerator.new()
	random.seed = 7
	for kind in FLOATS:
		_places.append([])
	for i in ground.size():
		if depths[i] < DEEP * 0.8 or random.randf() * ONE_FLOATS_IN > 1.0:
			continue
		var k := int(random.randf() < 0.55)
		var turned := Basis(Vector3.UP, random.randf() * TAU).scaled(
			Vector3.ONE * random.randf_range(0.6, 1.0)
		)
		@warning_ignore("integer_division")
		var at := Vector3(from.x + i % size.x, ground[i] + depths[i] - 0.01, from.y + i / size.x)
		_places[k].append([Transform3D(turned, at), ground[i]])
	for k in FLOATS.size():
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = _models.shared_mesh(FLOATS[k])
		many.instance_count = _places[k].size()
		var drawn := MultiMeshInstance3D.new()
		drawn.multimesh = many
		drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(drawn)
		_floating.append(drawn)


func _clear_floating() -> void:
	for node in _floating:
		node.queue_free()
	_floating.clear()
	_places.clear()


static func _times(some: PackedFloat32Array, others: PackedFloat32Array) -> PackedFloat32Array:
	var made := some.duplicate()
	for i in made.size():
		made[i] *= others[i]
	return made


## Each value evened out with those around it, so many points far. First along the rows and then
## along the columns, which costs a lot less.
static func _spread(some: PackedFloat32Array, size: Vector2i, far: int) -> PackedFloat32Array:
	var made := some
	for step: int in [1, size.x]:
		var before := made
		made = PackedFloat32Array()
		made.resize(before.size())
		var length := size.x if step == 1 else size.y
		var others := size.y if step == 1 else size.x
		for other in others:
			var start := other * (size.x if step == 1 else 1)
			var sum := 0.0
			for i in mini(far, length):
				sum += before[start + i * step]
			for i in length:
				if i + far < length:
					sum += before[start + (i + far) * step]
				if i - far - 1 >= 0:
					sum -= before[start + (i - far - 1) * step]
				made[start + i * step] = sum / (far * 2 + 1)
	return made
