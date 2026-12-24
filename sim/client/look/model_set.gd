extends RefCounted
## Puts models from models/ in a scene: painted, with their levels of detail set up.
## A model's meshes are named `<part>_lod<n>`, and its marked spots are empty nodes.

## Models that belong to people, and how much each kind of thing gives in the wind.
const Paints := preload("res://client/look/paints.gd")

const PEOPLE: Array[String] = ["adult", "elder", "child", "small_child"]
const SWAY := {
	"tree": 0.045,
	"tall_tree": 0.04,
	"young_tree": 0.06,
	"seedling": 0.2,
	"wild_berries": 0.05,
	"wild_nut_tree": 0.05,
	"wild_herbs": 0.3,
	"wild_reeds": 0.3,
	"old_oak": 0.02,
	"bush": 0.05,
	"washing": 0.10,
	"clothesline": 0.10,
	"grass": 0.9,
	"tall_grass": 0.6,
	"dune_grass": 0.8,
	"reeds": 0.45,
	"daisy": 0.6,
	"poppy": 0.6,
	"buttercup": 0.6,
	"clover": 0.0,
	"ground_tuft": 0.5,
	"fern": 0.35,
	"daisies": 0.6,
	"poppies": 0.6,
	"buttercups": 0.6,
	"cornflowers": 0.6,
	"yarrow": 0.5,
	"windflowers": 0.5,
	"banner_cloth": 0.16,
	"pennant": 0.35,
	"paper_lantern": 0.12,
}

## States of a model that don't show unless somebody asks for them.
const HIDDEN := {"woodpile": ["low", "half"], "wreck": ["low", "half"]}

var _paints: Paints
var _scenes := {}


func _init(paints: Paints) -> void:
	_paints = paints


func has_model(name: String) -> bool:
	return ResourceLoader.exists("res://models/medieval/%s.glb" % name)


func place(parent: Node3D, name: String, at: Vector3, turn := 0.0, size := 1.0) -> Node3D:
	if not _scenes.has(name):
		_scenes[name] = load("res://models/medieval/%s.glb" % name)
	var model: Node3D = (_scenes[name] as PackedScene).instantiate()
	parent.add_child(model)
	model.position = at
	model.rotation_degrees.y = turn
	model.scale = Vector3.ONE * size
	var parts := meshes(model)
	var reach := _reach(parts) * size
	for part: MeshInstance3D in parts:
		_paint(
			part.mesh, func(i: int, m: Material) -> void: part.set_surface_override_material(i, m)
		)
		part.set_instance_shader_parameter("person", 1.0 if name in PEOPLE else 0.0)
		part.set_instance_shader_parameter("sways", sway(name))
		part.set_instance_shader_parameter("late", _late(at) if sway(name) > 0.0 else 0.0)
		_set_range(part, reach)
		part.visible = part.name.left(-5) not in HIDDEN.get(name, [])
	return model


## One mesh of a model, painted, for drawing many of them at once. `paint` is the material for
## all of it, when it isn't the model's own. `part` is one mesh by its name, like `red_lod0`.
func shared_mesh(name: String, paint := "", part := "") -> Mesh:
	var scene: Node = (load("res://models/medieval/%s.glb" % name) as PackedScene).instantiate()
	var one: Node = scene.find_child(part, true, false) if part else meshes(scene)[0]
	var mesh := (one as MeshInstance3D).mesh.duplicate() as Mesh
	scene.free()
	_paint(mesh, func(i: int, m: Material) -> void: mesh.surface_set_material(i, m))
	if paint:
		for i in mesh.get_surface_count():
			mesh.surface_set_material(i, _paints.material(paint))
	return mesh


static func meshes(model: Node) -> Array[Node]:
	return model.find_children("*", "MeshInstance3D", true, false)


## All the room that a model takes, seen from its own middle.
static func box(model: Node3D) -> AABB:
	var whole := AABB()
	for mesh: MeshInstance3D in meshes(model):
		whole = mesh.get_aabb() if whole.size == Vector3.ZERO else whole.merge(mesh.get_aabb())
	return whole


## Every marked spot of one kind: `light`, `light_2` and so on.
static func spots(model: Node3D, kind: String) -> Array[Node3D]:
	var found: Array[Node3D] = []
	for node in model.find_children(kind + "*", "Node3D", true, false):
		if not node is MeshInstance3D:
			found.append(node as Node3D)
	return found


static func sway(name: String) -> float:
	return SWAY.get(name.rstrip("_0123456789"), 0.0)


## A third of the trees are still green in autumn, and a third have half turned.
static func _late(at: Vector3) -> float:
	return [0.0, 0.35, 0.8][posmod(roundi(at.x * 7.0 + at.z * 13.0), 3)]


func _paint(mesh: Mesh, put: Callable) -> void:
	for i in mesh.get_surface_count():
		put.call(i, _paints.material(mesh.surface_get_material(i).resource_name))


func _reach(parts: Array[Node]) -> float:
	var box := AABB()
	for part: MeshInstance3D in parts:
		box = box.merge(part.mesh.get_aabb())
	return box.size.length()


## The bigger the model, the farther away each level still shows.
func _set_range(part: MeshInstance3D, reach: float) -> void:
	var near := 8.0 + reach * 4.0
	var far := 20.0 + reach * 13.0
	match part.name.right(5):
		"_lod0":
			part.visibility_range_end = near
		"_lod1":
			part.visibility_range_begin = near
			part.visibility_range_end = far
		"_lod2":
			part.visibility_range_begin = far
