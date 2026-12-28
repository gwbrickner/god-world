extends RefCounted
## Many of the same model, drawn together. Its parts go into one mesh for each level of detail, and
## what's picked piece by piece has one for each number of pieces that are left (#727).

const ModelSet := preload("res://client/look/model_set.gd")

const GOODS := "goods_"
const LOG := "log_"
const BRANCHES := "branches"
## From how far away the simpler versions are enough: so many metres, and so many more for each
## metre that the model is big. Sooner than for a single one, because hundreds are there at once.
const NEAR := Vector2(10.0, 2.2)
const FAR := Vector2(22.0, 7.5)
const LEVELS := 3

var _models: ModelSet
var _about := {}  # model -> {parts: names, pieces, box}
var _meshes := {}  # [model, pieces] -> [[mesh, from, to], ...]


func _init(models: ModelSet) -> void:
	_models = models


## How many pieces of a model can be picked, or 0.
func pieces(model: String) -> int:
	return _look_at(model)["pieces"]


func high(model: String) -> float:
	return _look_at(model)["box"].end.y


## One node for each level of detail, and one that's only the shadow of the finest: what stands
## close by is drawn once for the eye and several times for the sun, and nobody sees in a shadow
## that it's from the simpler model.
func draw(model: String, left: int, places: Array) -> Array[MultiMeshInstance3D]:
	var found: Array[MultiMeshInstance3D] = []
	var levels := _levels(model, left)
	for level: Array in levels:
		found.append(_many(level[0], places, level[1], level[2]))
	if levels.size() > 1:
		found[0].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var shadow := _many(levels[1][0], places, levels[0][1], levels[0][2])
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		found.append(shadow)
	return found


static func _many(mesh: Mesh, places: Array, from: float, to: float) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = places.size()
	for i in places.size():
		many.set_instance_transform(i, places[i])
	var drawn := MultiMeshInstance3D.new()
	drawn.multimesh = many
	drawn.visibility_range_begin = from
	drawn.visibility_range_end = to
	return drawn


func _look_at(model: String) -> Dictionary:
	if model not in _about:
		var parent := Node3D.new()
		var whole := _models.place(parent, model, Vector3.ZERO)
		var names: Array = ModelSet.meshes(whole).map(
			func(mesh: Node) -> String: return String(mesh.name)
		)
		var numbers := names.map(
			func(part: String) -> int:
				for kind: String in [GOODS, LOG]:
					if part.begins_with(kind):
						return part.left(-5).trim_prefix(kind).to_int()
				return 0
		)
		_about[model] = {
			"parts": names, "pieces": numbers.max(), "box": ModelSet.box(whole) as AABB
		}
		parent.free()
	return _about[model]


## Whether a part shows with so many pieces left. A trunk goes from its thin end.
func _shows(model: String, part: String, left: int) -> bool:
	if part.begins_with(GOODS):
		return part.trim_prefix(GOODS).to_int() <= left
	if part.begins_with(LOG):
		return part.trim_prefix(LOG).to_int() > pieces(model) - left
	return part != BRANCHES or left > 1


func _levels(model: String, left: int) -> Array:
	var key := [model, left]
	if key in _meshes:
		return _meshes[key]
	var names: Array = _look_at(model)["parts"]
	var reach: float = _look_at(model)["box"].size.length()
	var ends: Array[float] = [NEAR.x + NEAR.y * reach, FAR.x + FAR.y * reach]
	var found := []
	for level in LEVELS:
		var parts := names.filter(
			func(name_of_it: String) -> bool:
				var is_level := name_of_it.ends_with("_lod%d" % level)
				return is_level and _shows(model, name_of_it.left(-5), left)
		)
		if parts.is_empty():
			continue
		var from: float = 0.0 if level == 0 else ends[level - 1]
		found.append([_in_one(model, parts), from, ends[level] if level < 2 else 0.0])
	if not found.is_empty():
		found[0][1] = 0.0
		found[-1][2] = 0.0  # the simplest one shows for ever
	_meshes[key] = found
	return found


## Several meshes as one, with one surface for each paint.
func _in_one(model: String, parts: Array) -> Mesh:
	if parts.size() == 1:
		return _models.shared_mesh(model, "", parts[0])
	var by_paint := {}  # material -> [arrays, format]
	for part: String in parts:
		var mesh := _models.shared_mesh(model, "", part)
		for i in mesh.get_surface_count():
			var paint := mesh.surface_get_material(i)
			var arrays := mesh.surface_get_arrays(i)
			if paint in by_paint:
				_append(by_paint[paint][0], arrays)
			else:
				by_paint[paint] = [arrays, (mesh as ArrayMesh).surface_get_format(i)]
	var made := ArrayMesh.new()
	for paint: Material in by_paint:
		var custom: int = by_paint[paint][1] & ~Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, by_paint[paint][0], [], {}, custom)
		made.surface_set_material(made.get_surface_count() - 1, paint)
	return made


static func _append(to: Array, more: Array) -> void:
	var before: int = to[Mesh.ARRAY_VERTEX].size()
	for channel in Mesh.ARRAY_MAX:
		if channel == Mesh.ARRAY_INDEX or to[channel] == null or more[channel] == null:
			continue
		var joined: Variant = to[channel]
		joined.append_array(more[channel])
		to[channel] = joined
	var indices: PackedInt32Array = to[Mesh.ARRAY_INDEX]
	for index: int in more[Mesh.ARRAY_INDEX]:
		indices.append(index + before)
	to[Mesh.ARRAY_INDEX] = indices
