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
## How high an adult's hips are. Poses are written for that size.
const ADULT_HIPS := 0.3
## Where an adult holds things in both arms, and where a wreath sits.
const ARMS := Vector3(0.0, 0.445, 0.275)
const BROW := Vector3(0.0, 0.985, 0.0)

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
	for held: String in ["item", "wreath"]:
		if who.has(held):
			_give(model, held, who[held])
	return model


## Puts a model from items.py in someone's arms, or a wreath on their head. `parts` are the
## ones to show: `{"item": {"model": "food", "parts": ["basket", "fish"]}}`.
func _give(model: Node3D, held: String, what: Dictionary) -> void:
	var bones: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var size := bones.get_bone_global_rest(0).origin.y / ADULT_HIPS
	var bone := bones.find_bone("spine" if held == "item" else "neck")
	var place := ARMS if held == "item" else BROW
	var hook := BoneAttachment3D.new()
	hook.bone_name = bones.get_bone_name(bone)
	bones.add_child(hook)
	var thing := _models.place(hook, what["model"], Vector3.ZERO)
	var rest := bones.get_bone_global_rest(bone)
	thing.transform = (
		rest.affine_inverse() * Transform3D(Basis.from_scale(Vector3.ONE * size), place * size)
	)
	for mesh: MeshInstance3D in ModelSet.meshes(thing):
		if what.has("parts") and mesh.name.left(-5) not in what["parts"]:
			mesh.free()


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


## Bends the bones. A pose says where a hand reaches (x is the villager's left, z is ahead, in
## metres for an adult) or which way each half of an arm points. Other bones get an angle
## forward, or three: forward, sideways and tilted. So a pose fits every size.
func pose(model: Node3D, name: String, body: String) -> void:
	var bones: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var wanted: Dictionary = data["poses"][name].duplicate()
	var always: Dictionary = data["bodies"].get(body, {})
	var size := bones.get_bone_global_rest(0).origin.y / ADULT_HIPS
	var turned := {}
	var joints := {}
	# The left arm comes last, because it may hold on to what's in the right hand.
	var order := range(bones.get_bone_count())
	order.sort_custom(func(a: int, b: int) -> bool: return _later(bones, a) < _later(bones, b))
	for bone: int in order:
		var key := bones.get_bone_name(bone)
		var parent := bones.get_bone_parent(bone)
		var before: Basis = turned.get(parent, Basis.IDENTITY)
		var rest := bones.get_bone_global_rest(bone).origin
		if parent >= 0:
			joints[bone] = (
				joints[parent] + before * (rest - bones.get_bone_global_rest(parent).origin)
			)
		else:
			joints[bone] = rest
		if key.begins_with("arm"):
			var side := key.trim_prefix("arm_")
			if wanted.has(side + "_hand"):
				var place: Array = wanted[side + "_hand"]
				_reach(bones, side, Vector3(place[0], place[1], place[2]) * size, joints, wanted)
			elif side == "left" and wanted.has("left_on_tool"):
				var hand := bones.find_bone("wrist_right")
				var along: Vector3 = turned[hand] * Vector3.UP * float(wanted["left_on_tool"])
				_reach(bones, side, joints[hand] + along * size, joints, wanted)
		turned[bone] = _turn(bones, bone, wanted.get(key, 0.0), always.get(key, 0.0), before)
		var own_rest := bones.get_bone_global_rest(bone).basis.orthonormalized()
		var parent_rest := Basis.IDENTITY
		if parent >= 0:
			parent_rest = bones.get_bone_global_rest(parent).basis.orthonormalized()
		var local: Basis = (before * parent_rest).inverse() * (turned[bone] * own_rest)
		bones.set_bone_pose_rotation(bone, local.get_rotation_quaternion())
	model.position.y -= float(wanted.get("down", 0.0)) * model.scale.y * size


func _later(bones: Skeleton3D, bone: int) -> int:
	var arm := bones.get_bone_name(bone).ends_with("_left") and bones.get_bone_parent(bone) > 0
	return bone + (100 if arm else 0)


## How far a bone has turned from its rest, in the model's own space.
func _turn(bones: Skeleton3D, bone: int, value: Variant, always: float, before: Basis) -> Basis:
	var key := bones.get_bone_name(bone)
	if key.begins_with("arm") or key.begins_with("fore"):
		if not value is Array:
			return before
		var tip := bones.find_bone(key.replace("fore", "wrist").replace("arm", "fore"))
		var rest := bones.get_bone_global_rest(tip).origin - bones.get_bone_global_rest(bone).origin
		var way := Vector3(value[0], value[1], value[2]).normalized()
		return Basis(Quaternion(rest.normalized(), way))
	var angles: Array = value if value is Array else [value, 0.0, 0.0]
	var bent := Basis.from_euler(
		Vector3(deg_to_rad(angles[0] + always), deg_to_rad(angles[1]), deg_to_rad(angles[2]))
	)
	# Hands stay level, so a tool points the same way whatever the arm does.
	return bent if key.begins_with("wrist") else before * bent


## Bends an arm so that its hand gets to a place, or as near as it can.
func _reach(
	bones: Skeleton3D, side: String, target: Vector3, joints: Dictionary, wanted: Dictionary
) -> void:
	var rests: Array[Vector3] = []
	for part: String in ["arm_", "fore_", "wrist_"]:
		rests.append(bones.get_bone_global_rest(bones.find_bone(part + side)).origin)
	var upper := rests[0].distance_to(rests[1])
	var lower := rests[1].distance_to(rests[2])
	var shoulder: Vector3 = joints[bones.find_bone("arm_" + side)]
	var way := target - shoulder
	var far := clampf(way.length(), absf(upper - lower) + 0.001, upper + lower - 0.001)
	way = way.normalized()
	var along := (upper * upper + far * far - lower * lower) / (2.0 * upper * far)
	# Elbows point down and a little outward.
	var out := Vector3(0.7 if side == "left" else -0.7, -1.0, 0.0)
	out = (out - way * out.dot(way)).normalized()
	var elbow := way * along + out * sqrt(maxf(1.0 - along * along, 0.0))
	var rest_of_it := shoulder + way * far - (shoulder + elbow * upper)
	wanted["arm_" + side] = [elbow.x, elbow.y, elbow.z]
	wanted["fore_" + side] = [rest_of_it.x, rest_of_it.y, rest_of_it.z]
