extends RefCounted
## Puts animals in a scene: their coat, what they're doing, and whether it's a hen or a
## rooster. The words for `doing` are in animal_moves.json.

const Palette := preload("res://client/look/palette.gd")
const ModelSet := preload("res://client/look/model_set.gd")
const AnimalMoves := preload("res://client/look/animal_moves.gd")

const FILE := "res://client/look/animals.json"
## How far the feet are from the middle, ahead and behind.
const LONG := {
	"sheep": 0.20,
	"dog": 0.16,
	"cat": 0.11,
	"rat": 0.045,
	"goose": 0.09,
	"chicken": 0.05,
	"chick": 0.02,
}
## The most an animal leans, in degrees.
const STEEPEST := 25.0
## How much of the moonlight they get that people have, so that one finds them at night but they
## don't glow. Under 0.5 the shader takes them for things, and their feet get damp like a wall.
const MOONLIT := 0.5

## Each kind's coats.
var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE))

var moves := AnimalMoves.new()

var _models: ModelSet
var _order: Array


func _init(models: ModelSet, palette: Palette) -> void:
	_models = models
	_order = palette.order


## `which` has the animal's kind, and may have its coat (a number), `doing`, part and scale.
## `start` and `still` are like a villager's.
func place(parent: Node3D, which: Dictionary, at: Vector3, turn := 0.0) -> Node3D:
	var kind: String = which["kind"]
	var model := _models.place(parent, kind, at, turn, which.get("scale", 1.0))
	var coats: Array = data[kind]["coats"]
	var coat: Array = coats[int(which.get("coat", 0)) % coats.size()]
	var hidden := "" if kind != "chicken" else "rooster"
	if which.get("part", "hen") == "rooster":
		hidden = "hen"
	for mesh: MeshInstance3D in ModelSet.meshes(model):
		if mesh.name.left(-5) == hidden:
			mesh.free()
			continue
		mesh.set_instance_shader_parameter("person", MOONLIT)
		mesh.set_instance_shader_parameter("catches_snow", 0.0)
		mesh.set_instance_shader_parameter("own", Vector4i(-1, _order.find(coat[0]), -1, -1))
		mesh.set_instance_shader_parameter("own_accent", _order.find(coat[1]))
	for lids: MeshInstance3D in model.find_children("lids_lod*", "MeshInstance3D", true, false):
		lids.visible = false
	var start: float = which.get("start", fposmod(at.x * 0.37 + at.z * 0.61, 1.0))
	moves.play(model, kind, which.get("doing", "stand"), start, which.get("still", false))
	return model


## Puts an animal on the ground there. `ground` gives the height at x and z. The animal leans with
## the slope, so all its feet stand on it.
func stand_on(model: Node3D, kind: String, ground: Callable, turn: float) -> void:
	var size := model.scale
	var at := model.position
	var ahead := Basis(Vector3.UP, deg_to_rad(turn))
	var long := _tilt(ground, at, ahead.z * LONG[kind])
	var wide := _tilt(ground, at, ahead.x * LONG[kind] * 0.5)
	ahead = Basis(wide, long.cross(wide).normalized(), long).orthonormalized()
	var way: Vector3 = ahead.z * LONG[kind]
	at.y = (_height(ground, at + way) + _height(ground, at - way)) * 0.5
	model.transform = Transform3D(ahead.scaled_local(size), at)


## Which way the ground goes there, from a little behind to a little ahead.
func _tilt(ground: Callable, at: Vector3, way: Vector3) -> Vector3:
	var most := tan(deg_to_rad(STEEPEST)) * way.length()
	var rise := (_height(ground, at + way) - _height(ground, at - way)) * 0.5
	return (way + Vector3.UP * clampf(rise, -most, most)).normalized()


func _height(ground: Callable, at: Vector3) -> float:
	return ground.call(at.x, at.z)
