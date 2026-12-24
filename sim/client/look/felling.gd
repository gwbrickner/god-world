extends Node3D
## A tree that somebody has cut: it creaks, tips over, bounces once and lies there, with its stump
## where it stood. Then its branches come off, and its trunk goes home piece by piece.
##   var felling := Felling.new(palette, models, tree, "tall_tree", way)
##   tree.get_parent().add_child(felling)
##   felling.landed.connect(...)     # the ground shakes, people cheer
##   felling.show_left(0.5)          # half of its wood has been carried off
## For one that fell before anybody was looking, call `lie()` right away. The tree itself stays
## yours: this hides it, and it's as it was again once this is gone.

signal landed

## It holds on for a moment, falls, and comes to rest.
const Palette := preload("res://client/look/palette.gd")
const ModelSet := preload("res://client/look/model_set.gd")
const Woods := preload("res://client/look/woods.gd")

const CREAKS := 1.2
const FALLS := 1.25
const RESTS := 1.9
## How far it leans while it still holds, how far it bounces, and how often, in degrees and seconds.
const HOLDS := 4.0
const TREMBLES := 0.35
const BOUNCES := 3.6
const BOUNCE := 0.42
## A tree of this height takes as long as above. Higher ones take longer.
const USUAL := 5.0
const LEAVES := 34
const LEAVES_FLY := 1.8
const PUFFS := 4
const DUST := 9
const DUST_FLIES := 1.3
## What lies there without branches: its pieces, from the thin end on, and where the thick end is.
const LOGS := 4
const TRUNK_FROM := 0.62
const TRUNK_LONG := 3.44
const WAYS := 24
## Nobody stands within so many degrees of where it goes.
const CLEAR_OF_PEOPLE := 50.0

var _palette: Palette
var _models: ModelSet
var _tree: Node3D
var _cut: Array
var _way: float
var _height_at: Callable
var _leafy: bool
var _high: float
var _wide: float
var _size: float
var _before: Transform3D
var _stood: Transform3D
var _rest: float
var _slower: float
var _time := 0.0
var _has_landed := false
var _stump: Node3D
var _trunk: Node3D
var _face: MeshInstance3D
var _leaves: MultiMeshInstance3D
var _starts: Array[Array] = []
var _dust: Array[MultiMeshInstance3D] = []
var _follows := {}


## `model` is what the tree is called in Woods, and `way` where it falls: `rotation.y` of somebody
## who looks there. `height_at(x, z)` is the ground, in the space of the tree's parent. Without it,
## it's as level as where the tree stands. A bare tree or a pine isn't `leafy`.
func _init(
	palette: Palette,
	models: ModelSet,
	tree: Node3D,
	model: String,
	way: float,
	height_at := Callable(),
	leafy := true
) -> void:
	_palette = palette
	_models = models
	_tree = tree
	_cut = Woods.CUTS[model]
	_way = way
	_height_at = height_at
	_leafy = leafy
	name = "Felling"


## Where to let it fall: away from everybody, and where nothing's in the way. `people` are spots,
## and `solid` is [spot, radius] for each house, tree and whatever else shouldn't be hit.
static func way_for(at: Vector2, high: float, people: Array[Vector2], solid: Array) -> float:
	var best := 0.0
	var most := -INF
	for i in WAYS:
		var way := TAU * i / WAYS
		var tip := at + Vector2(sin(way), cos(way)) * high
		var room := high * 0.5
		for thing: Array in solid:
			var near := Geometry2D.get_closest_point_to_segment(thing[0], at, tip)
			room = minf(room, near.distance_to(thing[0]) - float(thing[1]))
		for who in people:
			var off := who - at
			var turned := absf(angle_difference(way, atan2(off.x, off.y)))
			# Hitting somebody is far worse than hitting a wall.
			if off.length() < high * 1.3 and turned < deg_to_rad(CLEAR_OF_PEOPLE):
				room -= 100.0 * (deg_to_rad(CLEAR_OF_PEOPLE) - turned + 0.1)
			else:
				room += 0.02 * turned
		if room > most:
			most = room
			best = way
	return best


func _ready() -> void:
	_before = _tree.transform
	_stood = _before
	_stood.origin.y = _ground(Vector2.ZERO, _stood.origin.y)
	_size = _stood.basis.get_scale().y
	var box := ModelSet.box(_tree)
	_high = box.end.y * _size
	_wide = maxf(box.size.x, box.size.z) * _size / 2.0
	_slower = clampf(sqrt(_high / USUAL), 0.6, 1.3)
	_rest = float(_cut[2]) + _slope(_high * 0.7)
	for mesh: MeshInstance3D in ModelSet.meshes(_tree):
		_follows[mesh] = [
			mesh.get_instance_shader_parameter("follows_land"),
			mesh.get_instance_shader_parameter("sways")
		]
		# From now on this says where it is, and not the land under its middle.
		mesh.set_instance_shader_parameter("follows_land", 0.0)
		mesh.set_instance_shader_parameter("cut", Vector2(_cut[0], _cut[1]))
	_stump = _models.place(self, _cut[3], _stood.origin, rad_to_deg(_way), _cut[4] * _size)
	_trunk = _models.place(self, _cut[5], _stood.origin, rad_to_deg(_way), _cut[6] * _size)
	_trunk.rotation.x = deg_to_rad(_slope(TRUNK_LONG * _cut[6] * _size))
	_trunk.visible = false
	_add_face()
	_add_leaves()
	_add_dust()
	_show()


func _exit_tree() -> void:
	if not is_instance_valid(_tree):
		return
	_tree.transform = _before
	_tree.visible = true
	for mesh: MeshInstance3D in _follows:
		if is_instance_valid(mesh):
			mesh.set_instance_shader_parameter("follows_land", _follows[mesh][0])
			mesh.set_instance_shader_parameter("sways", _follows[mesh][1])
			mesh.set_instance_shader_parameter("cut", Vector2.ZERO)


func _process(delta: float) -> void:
	_time += delta
	_show()
	if _time >= lasts():
		_time = lasts()
		set_process(false)


## How long all of it takes, in seconds.
func lasts() -> float:
	return (CREAKS + FALLS) * _slower + RESTS


## Holds one moment, for a picture.
func stop_at(seconds: float) -> void:
	set_process(false)
	_time = clampf(seconds, 0.0, lasts())
	_show()


## It's down already, and nobody saw it.
func lie() -> void:
	_has_landed = true
	stop_at(lasts())


## How much of its wood is still here, from 1 to 0. With all of it there it lies as it fell. After
## that it's a trunk without branches, whose pieces go from the thin end, and at 0 only its stump
## is left.
func show_left(share: float) -> void:
	if share < 1.0 and not _has_landed:
		lie()
	_tree.visible = share >= 1.0
	_face.visible = share >= 1.0
	_trunk.visible = share > 0.0 and share < 1.0
	var pieces := ceili(clampf(share, 0.0, 1.0) * LOGS)
	for mesh: MeshInstance3D in ModelSet.meshes(_trunk):
		var part := mesh.name.left(-"_lod0".length())
		if part.begins_with("log_"):
			mesh.visible = part.trim_prefix("log_").to_int() > LOGS - pieces
		else:
			mesh.visible = pieces > 1


## How far over it leans after so many seconds, in degrees.
func lean_at(seconds: float) -> float:
	var creaks := CREAKS * _slower
	var falls := FALLS * _slower
	if seconds < creaks:
		var held := seconds / creaks
		return HOLDS * held * held + sin(seconds * 23.0) * TREMBLES * held * (1.0 - held)
	if seconds < creaks + falls:
		# Slowly at first, and then all at once.
		return lerpf(HOLDS, _rest, pow((seconds - creaks) / falls, 2.7))
	var since := seconds - creaks - falls
	var up := absf(sin(since / BOUNCE * PI)) * exp(-since * 4.2)
	return _rest - BOUNCES * up


func _show() -> void:
	var lean := deg_to_rad(lean_at(_time))
	var ahead := Vector3(sin(_way), 0.0, cos(_way))
	# It turns over the far edge of the stump.
	var edge := _stood.origin + ahead * float(_cut[1]) * _size + Vector3.UP * float(_cut[0]) * _size
	var tip := Basis(Vector3.UP.cross(ahead), lean)
	var over := Transform3D(tip, edge - tip * edge)
	_tree.transform = over * _stood
	_face.transform = _tree.transform * Transform3D(Basis.IDENTITY, Vector3.UP * float(_cut[0]))
	# On the ground the wind only gets at its top half.
	var still := clampf(lean / deg_to_rad(_rest), 0.0, 1.0)
	for mesh: MeshInstance3D in _follows:
		var sways: Variant = _follows[mesh][1]
		if sways != null:
			mesh.set_instance_shader_parameter("sways", float(sways) * (1.0 - 0.85 * still))
	var since := _time - (CREAKS + FALLS) * _slower
	if since >= 0.0 and not _has_landed:
		_has_landed = true
		landed.emit()
	_show_leaves(since)
	for puff in _dust:
		var age := clampf(since / DUST_FLIES, 0.0, 1.0)
		puff.visible = age > 0.0 and age < 1.0
		puff.set_instance_shader_parameter("age", age)


## They fly up where the crown hits the ground, and sail down.
func _show_leaves(since: float) -> void:
	_leaves.visible = _leafy and since > 0.0 and since < LEAVES_FLY
	if not _leaves.visible:
		return
	for i in _starts.size():
		var at: Vector3 = _starts[i][0]
		var push: Vector3 = _starts[i][1]
		var slows := (1.0 - exp(-since * 3.0)) / 3.0
		var place := at + push * slows + Vector3.DOWN * 0.42 * since * since
		place += Vector3(sin(since * 5.0 + i), 0.0, cos(since * 4.0 + i * 2.0)) * 0.10 * since
		place.y = maxf(place.y, _starts[i][2])
		var turn := Basis.from_euler(Vector3(since * 5.0 + i, i * 2.4, since * 3.5 + i * 1.7))
		var shrinks := 1.0 - smoothstep(LEAVES_FLY - 0.4, LEAVES_FLY, since)
		_leaves.multimesh.set_instance_transform(
			i, Transform3D(turn.scaled(Vector3.ONE * 1.5 * shrinks), place)
		)


## The pale wood that the axe has laid bare.
func _add_face() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = float(_cut[1]) * 0.93
	disc.bottom_radius = disc.top_radius * 0.93
	disc.height = 0.03
	disc.radial_segments = 12
	disc.rings = 0
	var wood := ShaderMaterial.new()
	wood.shader = load("res://client/look/shaders/wood_face.gdshader")
	wood.set_shader_parameter("wood", _palette.color("path"))
	wood.set_shader_parameter("heart", _palette.color("path-light"))
	disc.material = wood
	_face = MeshInstance3D.new()
	_face.mesh = disc
	add_child(_face)


func _add_leaves() -> void:
	var luck := RandomNumberGenerator.new()
	luck.seed = hash(_stood.origin.snapped(Vector3.ONE * 0.1))
	var ahead := Vector3(sin(_way), 0.0, cos(_way))
	var beside := Vector3(ahead.z, 0.0, -ahead.x)
	for i in LEAVES:
		var far := luck.randf_range(0.35, 0.95) * _high
		var side := luck.randf_range(-1.0, 1.0)
		var spot := _stood.origin + ahead * far + beside * side * _wide
		var ground := _ground(
			Vector2(spot.x, spot.z) - Vector2(_stood.origin.x, _stood.origin.z), _stood.origin.y
		)
		spot.y = ground + luck.randf_range(0.1, 0.8) * _wide
		var push := (
			beside * side * 2.2
			+ Vector3.UP * luck.randf_range(1.2, 3.2)
			+ ahead * luck.randf_range(-0.4, 0.9)
		)
		_starts.append([spot, push * sqrt(_high / USUAL), ground + 0.03])
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _models.shared_mesh("fallen_leaf")
	many.instance_count = LEAVES
	for i in LEAVES:
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, _starts[i][0]))
	_leaves = _flying(many)


func _add_dust() -> void:
	var material := ShaderMaterial.new()
	material.shader = load("res://client/look/shaders/motes.gdshader")
	material.set_shader_parameter("mote_color", _palette.color("path"))
	material.set_shader_parameter("dusty", 1.0)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = QuadMesh.new()
	(many.mesh as QuadMesh).size = Vector2.ONE * 2.0
	many.instance_count = DUST
	for i in DUST:
		many.set_instance_transform(i, Transform3D.IDENTITY)
	var ahead := Vector3(sin(_way), 0.0, cos(_way))
	for i in PUFFS:
		var puff := _flying(many)
		puff.material_override = material
		var spot := ahead * _high * (0.4 + 0.5 * i / (PUFFS - 1.0))
		var wide := clampf(_wide * 0.55, 0.25, 1.4)
		puff.position = _stood.origin + spot
		puff.position.y = _ground(Vector2(spot.x, spot.z), _stood.origin.y)
		puff.custom_aabb = AABB(Vector3(-2.5, -0.2, -2.5) * wide, Vector3(5.0, 2.5, 5.0) * wide)
		puff.set_instance_shader_parameter("room", Vector3.ONE * wide)
		puff.set_instance_shader_parameter("start", fposmod(i * 0.37, 1.0))
		_dust.append(puff)


func _flying(many: MultiMesh) -> MultiMeshInstance3D:
	var made := MultiMeshInstance3D.new()
	made.multimesh = many
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.visible = false
	add_child(made)
	return made


## How high the ground is, for a spot from the middle of the stump.
func _ground(off: Vector2, otherwise: float) -> float:
	if not _height_at.is_valid():
		return otherwise
	return _height_at.call(_before.origin.x + off.x, _before.origin.z + off.y)


## How much the ground falls away in front of it over so many metres, in degrees. Up is less than 0.
func _slope(far: float) -> float:
	var ahead := Vector2(sin(_way), cos(_way)) * far
	var falls := _ground(Vector2.ZERO, 0.0) - _ground(ahead, 0.0)
	return rad_to_deg(atan2(falls, far))
