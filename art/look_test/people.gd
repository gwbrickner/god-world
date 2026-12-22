class_name People
extends RefCounted
## Puts villagers in a scene: a body of the right size, the parts they wear, their own
## colours and a pose. What a trade wears and how a pose bends the bones is in people.json.
##
## Someone is a dictionary, and everything in it can be left out:
##   {"size": "adult", "trade": "farmer", "pose": "hold", "hair": "hair_bun", "cut": "dress",
##    "skin": 1, "hair_colour": 2, "top": "green", "legs": "timber", "family": "clothes_warm",
##    "with": "tool", "beard": true}
## `with` is what they hold: "tool", "load" or "none".

const FILE := "res://people.json"

var data: Dictionary

var _models: ModelSet
var _order: PackedStringArray


func _init(models: ModelSet, palette: Palette) -> void:
	_models = models
	_order = palette.order
	data = JSON.parse_string(FileAccess.get_file_as_string(FILE))


func place(parent: Node3D, who: Dictionary, at: Vector3, turn := 0.0) -> Node3D:
	var body: String = who.get("size", "adult")
	var model := _models.place(parent, body, at, turn, who.get("scale", 1.0))
	var shown := parts(who)
	var own := Vector4i(
		_order.find("skin_%d" % who.get("skin", 2)),
		_order.find(who.get("hair_colour", "hair_elder" if body == "elder" else "hair_2")),
		_order.find(who.get("top", "clothes_cool")),
		_order.find(who.get("legs", "timber"))
	)
	for mesh: MeshInstance3D in ModelSet.meshes(model):
		if mesh.name.left(-5) not in shown:
			mesh.free()
			continue
		mesh.set_instance_shader_parameter("person", 1.0)
		mesh.set_instance_shader_parameter("own", own)
		mesh.set_instance_shader_parameter(
			"own_accent", _order.find(who.get("family", "clothes_warm"))
		)
	pose(model, who.get("pose", "stand"), body)
	return model


## Somebody made up, for filling a village: the same numbers give the same person.
func someone(random: RandomNumberGenerator) -> Dictionary:
	var pick := func(from: Array) -> Variant: return from[random.randi() % from.size()]
	var colours: Dictionary = data["colours"]
	var who := {
		"size": pick.call(["adult", "adult", "adult", "adult", "elder", "child", "small_child"]),
		"skin": random.randi_range(1, 5),
		"hair_colour": pick.call(colours["hair"].slice(0, 4)),
		"top": pick.call(colours["top"]),
		"legs": pick.call(colours["legs"]),
		"family": pick.call(colours["family"]),
		"hair": pick.call(["hair_short", "hair_long", "hair_bun"]),
		"cut": pick.call(["tunic", "tunic", "dress"]),
	}
	match who["size"]:
		"adult":
			who["trade"] = pick.call(data["trades"].keys())
			who["pose"] = "hold"
			who["beard"] = who["cut"] == "tunic" and random.randf() < 0.3
		"elder":
			who["hair_colour"] = "hair_elder"
			who["with"] = "stick"
			who["pose"] = "hold"
			who["cut"] = pick.call(["robe", "dress"])
	return who


## The parts somebody shows, from their trade and their own looks.
func parts(who: Dictionary) -> Array[String]:
	var trade: Dictionary = data["trades"].get(who.get("trade", ""), {})
	var hat: String = who.get("hat", trade.get("hat", ""))
	var hair: String = who.get("hair", "hair_short")
	if hat in data["covers_hair"]:
		hair = "hair_fringe"
	var shown: Array[String] = ["body", who.get("cut", "tunic"), hair]
	shown.append_array(who.get("wears", trade.get("wears", [])))
	if hat:
		shown.append(hat)
	elif hair != "hair_ring":
		shown.append("hair_top")
	if who.get("beard", false):
		shown.append("beard")
	var held: String = who.get("with", "tool")
	if held in ["tool", "load"]:
		held = trade.get(held, "")
	if held not in ["", "none"]:
		shown.append(held)
	return shown


## Bends the bones. A pose gives arms the way they point (x is the villager's left, z is
## ahead), and other bones an angle forward, so it fits every size.
func pose(model: Node3D, name: String, body: String) -> void:
	var bones: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var wanted: Dictionary = data["poses"][name]
	var always: Dictionary = data["bodies"].get(body, {})
	var turned := {}
	for bone in bones.get_bone_count():
		var key := bones.get_bone_name(bone)
		var parent := bones.get_bone_parent(bone)
		var before: Basis = turned.get(parent, Basis.IDENTITY)
		var now := before
		var value: Variant = wanted.get(key, 0.0)
		if value is Array:
			var tip := bones.find_bone(key.replace("fore", "wrist").replace("arm", "fore"))
			var rest := (
				bones.get_bone_global_rest(tip).origin - bones.get_bone_global_rest(bone).origin
			)
			var way := Vector3(value[0], value[1], value[2]).normalized()
			now = Basis(Quaternion(rest.normalized(), way))
		elif key.begins_with("wrist"):
			# Hands stay level, so a tool stays upright whatever the arm does.
			now = Basis(Vector3.RIGHT, deg_to_rad(value))
		else:
			now = before * Basis(Vector3.RIGHT, deg_to_rad(value + always.get(key, 0.0)))
		turned[bone] = now
		var own_rest := bones.get_bone_global_rest(bone).basis.orthonormalized()
		var parent_rest := (
			bones.get_bone_global_rest(parent).basis.orthonormalized()
			if parent >= 0
			else Basis.IDENTITY
		)
		var local := (before * parent_rest).inverse() * (now * own_rest)
		bones.set_bone_pose_rotation(bone, local.get_rotation_quaternion())
	model.position.y -= (
		float(wanted.get("down", 0.0))
		* model.scale.y
		* bones.get_bone_global_rest(0).origin.y
		/ 0.3
	)
