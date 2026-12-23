extends Node3D
## What the years do to the village's well. The rim gets dips where people lean on it and a groove
## where the rope runs, and a small sign is carved into the stones for every birth and wedding.
##   var worn := WornWell.new(models, well)     # `well` is the model, in the scene or not
##   well.add_child(worn)
##   worn.show_years(12.0)
##   worn.show_signs(["birth", "wedding", "birth"])      # the whole history, oldest first
##   worn.sign_at(point)                                 # which of them is there, or -1
## Nothing else counts, so somebody who comes later sees the same well.

const ModelSet := preload("res://client/look/model_set.gd")

const SIGNS: Array[String] = ["birth", "wedding"]
## After so many years the rim is as worn as it gets. The first years do the most.
const WORN_AFTER := 40.0
## The dips: how far round the well from the groove, how wide they are to each side (both in
## degrees), and how deep, as a share of DEEP metres.
const DIPS: Array[Vector3] = [
	Vector3(0.0, 21.0, 1.0),
	Vector3(97.0, 17.0, 0.75),
	Vector3(178.0, 24.0, 0.9),
	Vector3(-118.0, 16.0, 0.6),
]
const DEEP := 0.078
## Over the whole rim, and the more so towards its edges.
const ALL_ROUND := 0.010
const EDGES := 0.15
const GROOVE := 0.034
const GROOVE_WIDE := 0.036
## There's always this much left of the stones, as a share of how thick they were.
const LEFT := 0.18
## Worn stone is lighter: how much of the paint on edges it gets.
const LIGHTER := 0.75
## Signs on one stone: across and down, and how far apart.
const ACROSS := 4
const DOWN := 2
const APART := Vector2(0.078, 0.082)
## Each one is cut by hand: how far it may be turned, in degrees, and how much bigger or smaller.
const CROOKED := 9.0
const UNEVEN := 0.09
const NEAR_ENOUGH := 0.05
const SEEN_FROM := 22.0

var _rim: Array[MeshInstance3D] = []
var _whole: Array[Mesh] = []  # the rim's meshes as they came
var _groove := 0.0  # which way it is from the middle, in radians
var _places: Array[Transform3D] = []
var _signs: Dictionary[String, MultiMeshInstance3D] = {}
var _count := 0


func _init(models: ModelSet, well: Node3D) -> void:
	for mesh: MeshInstance3D in ModelSet.meshes(well):
		if String(mesh.name).begins_with("rim_"):
			_rim.append(mesh)
			_whole.append(mesh.mesh)
	var groove: Node3D = ModelSet.spots(well, "groove")[0]
	_groove = atan2(groove.position.x, groove.position.z)
	var stones := ModelSet.spots(well, "mark")
	stones.sort_custom(func(a: Node3D, b: Node3D) -> bool: return _number(a) < _number(b))
	_places = _find_places(stones)
	for sign: String in SIGNS:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = models.shared_mesh("well_marks", "", sign + "_lod0")
		var shown := MultiMeshInstance3D.new()
		shown.multimesh = many
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shown.visibility_range_end = SEEN_FROM
		add_child(shown)
		_signs[sign] = shown


## How many signs there's room for. When there are more, the oldest have worn away, and the new
## ones are cut in their places.
func room() -> int:
	return _places.size()


func show_years(years: float) -> void:
	var worn := sqrt(clampf(years / WORN_AFTER, 0.0, 1.0))
	for i in _rim.size():
		_rim[i].mesh = _whole[i] if worn <= 0.0 else _worn_down(_whole[i], worn)


func show_signs(signs: Array) -> void:
	_count = signs.size()
	var there := {}
	for i in range(maxi(_count - room(), 0), _count):
		(there.get_or_add(signs[i], []) as Array).append(_places[i % room()])
	for sign: String in _signs:
		var all: Array = there.get(sign, [])
		var many := _signs[sign].multimesh
		many.instance_count = all.size()
		for i in all.size():
			many.set_instance_transform(i, all[i])
		_signs[sign].visible = not all.is_empty()


## The number of the sign at a point, seen from the well, or -1. For who it was, and when.
func sign_at(point: Vector3) -> int:
	var found := -1
	var near := NEAR_ENOUGH
	for i in mini(_count, room()):
		var far := _places[i].origin.distance_to(point)
		if far < near:
			near = far
			found = i
	if found < 0:
		return -1
	# In a place that's been used again, it's the newest one.
	return found + (_count - 1 - found) / room() * room()


## How far the rim has sunk at a point of its top, in metres, when it's worn all the way.
func sinks_at(x: float, z: float) -> float:
	var far := Vector2(x, z).length()
	var away := rad_to_deg(angle_difference(_groove, atan2(x, z)))
	var deep := ALL_ROUND
	for dip in DIPS:
		var off := absf(wrapf(away - dip.x, -180.0, 180.0)) / dip.y
		if off < 1.0:
			deep += DEEP * dip.z * (0.5 + 0.5 * cos(PI * off))
	var beside := absf(deg_to_rad(away)) * far / GROOVE_WIDE
	if beside < 1.0:
		deep += GROOVE * (1.0 - beside * beside)
	return deep


func _worn_down(mesh: Mesh, worn: float) -> ArrayMesh:
	var box := mesh.get_aabb()
	var middle := box.size.x / 2.0
	var result := ArrayMesh.new()
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		for i in at.size():
			# The top goes down, and the foot of the stones stays.
			var up := clampf((at[i].y - box.position.y) / box.size.y, 0.0, 1.0)
			var edge := (
				1.0 + EDGES * absf(Vector2(at[i].x, at[i].z).length() / middle - 0.86) / 0.14
			)
			var step := 0.01
			var here := sinks_at(at[i].x, at[i].z) * worn * edge
			var slope := Vector2(
				sinks_at(at[i].x + step, at[i].z) - sinks_at(at[i].x - step, at[i].z),
				sinks_at(at[i].x, at[i].z + step) - sinks_at(at[i].x, at[i].z - step)
			)
			slope *= worn * edge * up / (2.0 * step)
			var out := normals[i]
			normals[i] = (out + Vector3(slope.x, 0.0, slope.y) * maxf(out.y, 0.0)).normalized()
			at[i].y -= minf(here, box.size.y * (1.0 - LEFT)) * up
			if not colours.is_empty() and out.y > 0.3:
				colours[i].r *= 1.0 - LIGHTER * clampf(here / DEEP, 0.0, 1.0)
		arrays[Mesh.ARRAY_VERTEX] = at
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colours
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		result.surface_set_material(surface, mesh.surface_get_material(surface))
	return result


## `mark` is the first stone, and then `mark_2` and so on, which isn't how they come.
static func _number(stone: Node3D) -> int:
	return maxi(String(stone.name).get_slice("_", 1).to_int(), 1) if "_" in stone.name else 1


## Stone after stone, and on each one from the left to the right like writing.
func _find_places(stones: Array[Node3D]) -> Array[Transform3D]:
	var found: Array[Transform3D] = []
	for stone in stones:
		for i in ACROSS * DOWN:
			var luck := hash("%s %d" % [stone.name, i])
			var turn := deg_to_rad((float(luck % 101) / 50.0 - 1.0) * CROOKED)
			var size := 1.0 + (float(luck / 101 % 101) / 50.0 - 1.0) * UNEVEN
			var x := (i % ACROSS - (ACROSS - 1) / 2.0) * APART.x
			var y := ((DOWN - 1) / 2.0 - i / ACROSS) * APART.y
			var own := Basis(Vector3.BACK, turn).scaled(Vector3.ONE * size)
			found.append(stone.transform * Transform3D(own, Vector3(x, y, 0.0)))
	return found
