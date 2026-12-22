class_name Animals
extends RefCounted
## Puts animals in a scene: their coat, their pose, and whether it's a hen or a rooster.

const FILE := "res://animals.json"

## Each kind's coats and poses.
var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE))

var _models: ModelSet
var _order: Array


func _init(models: ModelSet, palette: Palette) -> void:
	_models = models
	_order = palette.order


## `which` has the animal's kind, and may have its coat (a number), pose, part and scale.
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
		mesh.set_instance_shader_parameter("person", 1.0)
		mesh.set_instance_shader_parameter("own", Vector4i(-1, _order.find(coat[0]), -1, -1))
		mesh.set_instance_shader_parameter("own_accent", _order.find(coat[1]))
	pose(model, data[kind]["poses"][which.get("pose", "stand")])
	return model


## Turns each bone by an angle forward, or by three: forward, sideways and tilted.
func pose(model: Node3D, wanted: Dictionary) -> void:
	var bones: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	for name: String in wanted:
		if name == "down":
			continue
		var bone := bones.find_bone(name)
		var turns: Array = wanted[name] if wanted[name] is Array else [wanted[name], 0.0, 0.0]
		var bent := Basis.from_euler(
			Vector3(deg_to_rad(turns[0]), deg_to_rad(turns[1]), deg_to_rad(turns[2]))
		)
		var own := bones.get_bone_global_rest(bone).basis.orthonormalized()
		var before := own * bones.get_bone_rest(bone).basis.orthonormalized().inverse()
		bones.set_bone_pose_rotation(
			bone, (before.inverse() * bent * own).get_rotation_quaternion()
		)
	model.position.y -= float(wanted.get("down", 0.0)) * model.scale.y
