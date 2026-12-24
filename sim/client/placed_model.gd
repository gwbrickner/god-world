extends Node3D
## One model standing on the island: painted, with its levels of detail, and showing only the
## parts that are true right now. A model's meshes are named `<part>_lod<n>`, and its marked
## spots (`smoke`, `light`, `light_2`) are empty nodes. See "Made to fit the game" in
## docs/art-bible.md.

const Materials := preload("res://client/look/materials.gd")

## A gathering place is `full` above the first share of what it can hold, `half` above the
## second, and `low` below that. With nothing left it shows none of them. Placeholders.
const FULL_ABOVE := 2.0 / 3.0
const HALF_ABOVE := 1.0 / 3.0

## How long a lamp takes to go on or out, in seconds.
const LAMP_FADES := 0.5

## A part lower than this, like a foundation, is there from the start of its stage. A cut that
## runs along its floor would tear it.
const FLAT := 0.7

## The sea in front of a place on the shore, for where the ground has none.
const WATER := "water"

## What lies in front of a store, so an empty one looks empty.
const GOODS := "goods"

## How far along z the sea begins, for a place on the shore. NAN for any other.
var shore := NAN
## How strong its lamps and windows are, as a share of the usual.
var lamp_share := 1.0:
	set(value):
		if value != lamp_share:
			lamp_share = value
			_glow(_lit)

var _materials: Materials
var _model: Node3D
var _parts: Dictionary[String, Array] = {}  # part -> its meshes, one for each level of detail
var _stages: Array
var _states: Array
var _amount: float
var _growing := ""  # the state that isn't all there yet
var _darkness := 0.0
var _is_lit := false
var _lit := 0.0  # on the way there, from 0 to 1
var _fade: Tween
var _size: AABB
var _smoke: Array[Node3D] = []
var _lamps: Array[Node3D] = []


## `about` is the model's entry in models.json.
func _init(scene: PackedScene, about: Dictionary, materials: Materials) -> void:
	_materials = materials
	_stages = about.get("stages", [])
	_states = about.get("states", [])
	_amount = about.get("amount", 0.0)
	shore = about.get("shore", NAN)
	_model = scene.instantiate()
	add_child(_model)
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		var part := String(mesh.name).left(-"_lod0".length())
		_parts.get_or_add(part, []).append(mesh)
	_size = _box_of(_parts.keys())
	for part in _parts:
		for mesh: MeshInstance3D in _parts[part]:
			_paint(mesh)
			mesh.set_instance_shader_parameter("lit", 0.0)
			_set_range(mesh, _size.size.length())
	show_state("full")


## How much room all of it takes, seen from the model's own middle.
func size() -> AABB:
	return _size


## What the building's stages are called, in order.
func stages() -> Array:
	return _stages


## How much a gathering place holds when it's full. 0 leaves what models.json says.
func set_amount(amount: float) -> void:
	if amount > 0.0:
		_amount = amount


## The room its walls take up, without the roof over them. All of it for a model without walls.
func walls() -> AABB:
	return _box_of(["foundation"]) if "foundation" in _parts else _size


## Where the door is, or null.
func door() -> Node3D:
	var doors := _spots("door")
	return null if doors.is_empty() else doors[0] as Node3D


func parts() -> Array:
	return _parts.keys()


func is_showing(part: String) -> bool:
	return part in _parts and _parts[part][0].visible


func show_part(part: String, is_shown: bool) -> void:
	for mesh: MeshInstance3D in _parts.get(part, []):
		mesh.visible = is_shown


## Of the parts that are states, only one shows. None does for a word that the model has no
## part for, like a field that's `empty`. One that comes slowly over the years is there from the
## ground `up_to` a share of its height.
func show_state(state: String, up_to := 1.0) -> void:
	for part: String in _states:
		show_part(part, part == state)
	if up_to < 1.0:
		_growing = state
		_grow(state, up_to)
	elif not _growing.is_empty():
		for mesh: MeshInstance3D in _parts.get(_growing, []):
			_paint(mesh)
		_growing = ""


## How much is left at a place where people gather.
func show_left(count: float) -> void:
	var share := count / _amount if _amount > 0.0 else 1.0
	if count <= 0.0:
		show_state("empty")
	else:
		show_state("full" if share > FULL_ABOVE else "half" if share > HALF_ABOVE else "low")


## A building going up: the stages that are done, and the one they're at from the ground up to
## a line. `progress` is that of the whole building, from 0 to 1.
func show_stage(stage: int, progress: float) -> void:
	if _stages.is_empty():
		for part in _parts:
			_grow(part, progress)
		return
	for part in _parts:
		var at := _stages.find(_stage_of(part))
		show_part(part, at >= 0 and at <= stage)
		for mesh: MeshInstance3D in _parts[part]:
			_paint(mesh, at == stage)
	if stage >= _stages.size():
		return
	var part: String = _stages[stage]
	var share := clampf(progress * _stages.size() - stage, 0.0, 1.0)
	var pieces := _parts.keys().filter(
		func(one: String) -> bool: return one != part and _stage_of(one) == part
	)
	if part in _parts:
		# What the pieces stand on is there before the first of them.
		var is_all := _box_of([part]).size.y < FLAT or not pieces.is_empty()
		_grow(part, 1.0 if is_all else share)
	for piece: String in pieces:
		var number := piece.trim_prefix(part + "_").to_int()
		var its_share := clampf(share * pieces.size() - (number - 1), 0.0, 1.0)
		show_part(piece, its_share > 0.0)
		_grow(piece, its_share)


## A stage whose pieces come one after the other has a part for each, like `jars_1` to `jars_5`.
func _stage_of(part: String) -> String:
	var number := part.get_slice("_", part.get_slice_count("_") - 1)
	var stage := part.trim_suffix("_" + number)
	return stage if number.is_valid_int() and stage in _stages else part


## Shows a part up to a line that goes from its bottom to its top. A model without stages has one
## line for all of it.
func _grow(part: String, share: float) -> void:
	var box := _size if _stages.is_empty() else _box_of([part])
	for mesh: MeshInstance3D in _parts.get(part, []):
		_paint(mesh, true)
		mesh.set_instance_shader_parameter("built", box.position.y + box.size.y * share)


func show_hearth(is_lit: bool) -> void:
	if is_lit and _smoke.is_empty():
		for spot in _spots("smoke"):
			var start := fposmod(position.x * 0.37 + position.z * 0.21, 1.0)
			var puffs := _materials.smoke(start)
			puffs.rotation.y = -rotation.y  # the wind is the same for every house
			_smoke.append(_put(puffs, spot))
	for smoke in _smoke:
		smoke.visible = is_lit


## The windows glow, and light falls out of them.
func show_lamp(is_lit: bool) -> void:
	if is_lit and _lamps.is_empty():
		for spot in _spots("light"):
			_lamps.append(_put(_materials.lamplight(_lamps.is_empty()), spot))
		grow_dark(_darkness)
	if _is_lit == is_lit:
		return
	_is_lit = is_lit
	if _fade != null:
		_fade.kill()
	if is_inside_tree():
		_fade = create_tween()
		_fade.tween_method(_glow, _lit, float(is_lit), LAMP_FADES)
	else:
		_glow(float(is_lit))


func _glow(lit: float) -> void:
	_lit = lit
	for lamp in _lamps:
		lamp.visible = lit > 0.0
	grow_dark(_darkness)
	for part in _parts:
		for mesh: MeshInstance3D in _parts[part]:
			mesh.set_instance_shader_parameter("lit", lit * lamp_share)


## Lamplight is only as strong as it's dark, from 0 to 1. The windows' glow is the same for the
## whole island: the shaders' global `lamps`.
func grow_dark(darkness: float) -> void:
	_darkness = darkness
	for i in _lamps.size():
		(_lamps[i] as OmniLight3D).light_energy = (
			_materials.lamp_energy(i == 0) * darkness * _lit * lamp_share
		)


## It goes up and down with the land in its shader, up to so many metres.
func follow_land(most: float) -> void:
	for part in _parts:
		for mesh: MeshInstance3D in _parts[part]:
			mesh.set_instance_shader_parameter("follows_land", 1.0)
			mesh.extra_cull_margin = most


## How far it leans in the wind, for each metre of its height.
func sway(share: float) -> void:
	for part in _parts:
		for mesh: MeshInstance3D in _parts[part]:
			mesh.set_instance_shader_parameter("sways", share)


func has_smoke() -> bool:
	return _smoke.any(func(smoke: Node3D) -> bool: return smoke.visible)


func has_lamplight() -> bool:
	return _is_lit and not _lamps.is_empty()


func has_spot(kind: String) -> bool:
	return not _spots(kind).is_empty()


## Where people stand to use it, on the island: +z is the way they look.
## With "sleep" it's the foot of each bed that one can see.
func work_spots(kind := "work") -> Array[Transform3D]:
	var found: Array[Transform3D] = []
	for spot: Node3D in _spots(kind):
		found.append(spot.global_transform)
	return found


## Every marked spot of one kind: `light`, `light_2` and so on.
func _spots(kind: String) -> Array[Node]:
	return _model.find_children(kind + "*", "Node3D", true, false).filter(
		func(node: Node) -> bool: return not node is MeshInstance3D
	)


func _put(thing: Node3D, spot: Node3D) -> Node3D:
	spot.add_child(thing)
	return thing


func _box_of(names: Array) -> AABB:
	var box := AABB()
	for part: String in names:
		for mesh: MeshInstance3D in _parts.get(part, []):
			box = mesh.get_aabb() if box.size == Vector3.ZERO else box.merge(mesh.get_aabb())
	return box


func _paint(mesh: MeshInstance3D, is_growing := false) -> void:
	for i in mesh.mesh.get_surface_count():
		var kind := mesh.mesh.surface_get_material(i).resource_name
		mesh.set_surface_override_material(
			i, _materials.growing() if is_growing else _materials.paint(kind)
		)


## The bigger the model, the farther away each level still shows. As in the look test.
func _set_range(mesh: MeshInstance3D, reach: float) -> void:
	var near := 8.0 + reach * 4.0
	var far := 20.0 + reach * 13.0
	match String(mesh.name).right("_lod0".length()):
		"_lod0":
			mesh.visibility_range_end = near
		"_lod1":
			mesh.visibility_range_begin = near
			mesh.visibility_range_end = far
		"_lod2":
			mesh.visibility_range_begin = far
