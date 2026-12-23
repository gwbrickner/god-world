extends RefCounted
## Short gestures, played once on top of what a villager is doing: a wave, a laugh, a hug.
## gestures.json has them in the same words as moves.json. Here they're turned into bent bones,
## and GestureLayer lays those over the movement.
##
## A gesture is written for somebody with empty hands. One with `hands` 1 is for the right hand,
## and is mirrored when that one is full. A hand that holds something stays where it is.
## `whole` ones use the legs too, but only for somebody who stands still. With a `pair` two
## people do it together, "face" to face or side by "side", and stand `apart` that far.
## `grown` ones are only for adults and elders with each other: never by or with a child.

const ModelSet := preload("res://client/look/model_set.gd")
const People := preload("res://client/look/people.gd")
const Moves := preload("res://client/look/moves.gd")
const GestureLayer := preload("res://client/look/gesture_layer.gd")
const StanceLayer := preload("res://client/look/stance_layer.gd")
const Poser := preload("res://client/look/poser.gd")
const Feet := preload("res://client/look/feet.gd")
const Lead := preload("res://client/look/lead.gd")

const FILE := "res://client/look/gestures.json"
const EVERY := 1.0 / 20.0
## How somebody stands with something in one hand, or in both. A tool goes farther out than
## usual, so that it's not in the way of a head.
const HOLDING := {"none": "stand", "right": "hold_out", "left": "basket", "both": "carry"}
const IN_BOTH: Array[String] = [
	"logs", "stone", "plank", "book", "loaves", "baby", "bucket", "rope", "oars"
]
const IN_LEFT: Array[String] = ["basket"]
const IN_RIGHT: Array[String] = [
	"axe",
	"pick",
	"rod",
	"hoe",
	"hammer",
	"mallet",
	"herbs",
	"sickle",
	"bread",
	"toy",
	"stick",
	"shovel",
]
## What somebody can do lying ill in bed. Asleep, nothing.
const IN_BED: Array[String] = ["cough", "shiver", "yawn"]
## Next to an adult, everybody smaller than this is a child.
const GROWN_FROM := 0.8
const WALKS: Array[String] = [
	"walk", "carry", "lead_animal", "run", "walk_cane", "limp", "walk_tired", "walk_grumpy"
]
const UPPER: Array[String] = ["spine", "neck", "arm", "fore", "wrist"]

var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE))

var _people: Dictionary
var _moves: Moves
var _baked := {}
var _unknown := {}


func _init(people: Dictionary, moves: Moves) -> void:
	_people = people
	_moves = moves


## Somebody makes a gesture, once, and goes on with what they were doing. `other` is who they do
## it with. With `at` (0 to 1) they stop right there, for a picture.
func play(model: Node3D, word: String, body: String, other: Node3D = null, at := -1.0) -> void:
	if not data.has(word):
		if not _unknown.has(word):
			_unknown[word] = true
			push_warning("There's no gesture for '%s'" % word)
		return
	if (
		data[word].get("grown", false)
		and not (is_grown(model) and (other == null or is_grown(other)))
	):
		return
	var doing := _doing(model)
	var move: Dictionary = _moves.data.get(doing, {})
	var lies: bool = move.has("lies")
	if lies and (doing == "sleep" or word not in IN_BED):
		return
	var bones := People.skeleton(model)
	var layer := bones.get_node_or_null(GestureLayer.NAME) as GestureLayer
	if layer == null:
		layer = GestureLayer.new()
		layer.name = GestureLayer.NAME
		layer.model = model
		bones.add_child(layer)
		# After the stance, which it covers, and before the feet, which then stay on the ground.
		var stance := bones.get_node_or_null(StanceLayer.NAME)
		bones.move_child(layer, 0 if stance == null else stance.get_index() + 1)
	var way := {"word": word, "body": body, "holds": holds(model), "size": 1.0, "left": false}
	way["left"] = data[word].get("hands", 0) == 1 and way["holds"] == "right"
	if other != null:
		way["size"] = snappedf(_tall(other) / _tall(model), 0.1)
		if data[word].get("pair", "") == "side":
			way["left"] = model.to_local(other.global_position).x > 0.0
	# Whoever works with both hands stops for a moment. Others go on with what the gesture leaves.
	var works: bool = move.get("with", "none") not in ["none", "load"]
	var still: bool = move.get("stands", true) and doing not in WALKS and not _kneels(move)
	layer.start(bake(bones, way), data[word], works, still)
	layer.eyes_shut = move.get("eyes_shut", false)
	layer.other = other
	layer.near = apart(word, model, other) + GestureLayer.LEAVES if other != null else 0.0
	if at >= 0.0:
		layer.hold(at)
	elif still and data[word].get("whole", false) and bones.has_node(Feet.NAME):
		(bones.get_node(Feet.NAME) as Feet).bridge(data[word]["seconds"])


static func is_grown(model: Node3D) -> bool:
	return Poser.size_of(People.skeleton(model)) >= GROWN_FROM


## Ends a gesture early. The arms go back to what they were doing.
func stop(model: Node3D) -> void:
	var layer := People.skeleton(model).get_node_or_null(GestureLayer.NAME) as GestureLayer
	if layer != null:
		layer.stop()


## Which hands are full: "none", "left", "right" or "both".
func holds(model: Node3D) -> String:
	if People.skeleton(model).has_node("Item"):
		return "both"
	var found := "right" if People.skeleton(model).has_node(Lead.NAME) else "none"
	for mesh: MeshInstance3D in ModelSet.meshes(model):
		if not mesh.visible:
			continue  # the game keeps every tool on a villager, and shows one
		var part := mesh.name.left(-5)
		if part in IN_BOTH:
			return "both"
		if part in IN_LEFT:
			found = "left"
		elif part in IN_RIGHT:
			found = "right"
	return found


## How far from each other two people stand for it, in metres from middle to middle.
func apart(word: String, one: Node3D, other: Node3D) -> float:
	return float(data[word].get("apart", 0.7)) * (_tall(one) + _tall(other)) * 0.5


## Where two people should stand for it, and which way they face: [[place, turn], [place, turn]],
## with the turn in degrees. It's as near as can be to where they are.
func places(word: String, one: Node3D, other: Node3D) -> Array:
	var way := other.position - one.position
	way.y = 0.0
	way = way.normalized() if way.length() > 0.01 else Vector3.BACK
	var middle := (one.position + other.position) * 0.5
	var half := apart(word, one, other) * 0.5
	var turn := rad_to_deg(atan2(way.x, way.z))
	var turns := [turn, turn + 180.0]
	if data[word].get("pair", "") == "side":
		# Both look the way the first one already does, as near as that gets.
		var side := 90.0 if way.cross(one.basis.z).y > 0.0 else -90.0
		turns = [turn + side, turn + side]
	return [[middle - way * half, turns[0]], [middle + way * half, turns[1]]]


## The bent bones, 20 times a second: made the first time somebody does it this way.
func bake(bones: Skeleton3D, way: Dictionary) -> Dictionary:
	var key := str(way.values())
	if not _baked.has(key):
		var always: Dictionary = _people["bodies"].get(way["body"], {})
		var turns: Array[Array] = []
		var hips: Array[Vector3] = []
		var count := ceili(float(data[way["word"]]["seconds"]) / EVERY)
		for i in count + 1:
			var poser := Poser.new(bones, moment(way, float(i) / count), always)
			turns.append(poser.turns)
			hips.append(poser.hips)
		_baked[key] = {"turns": turns, "hips": hips, "own": _own(bones, way)}
	return _baked[key]


## The whole pose at one moment of a gesture.
func moment(way: Dictionary, when: float) -> Dictionary:
	var move: Dictionary = data[way["word"]]
	var now: Dictionary = _people["poses"][HOLDING[way["holds"]]].duplicate()
	now["stands"] = true
	for key: String in move["moments"]:
		var value: Variant = Moves.between(move["moments"][key], minf(when, 0.9999))
		var bone := key
		if way["left"]:
			bone = _other_side(key)
			value = _mirrored(key, value)
		var side := "left" if "left" in bone else "right"
		if _is_arm(bone):
			if way["holds"] in [side, "both"]:
				continue
			# A pose says where the hand is or how the arm points, not both.
			for old: String in [side + "_hand"] if bone.begins_with("arm") else []:
				now.erase(old)
		now[bone] = value
	if move.get("pair", "") == "face":
		_fit(now, clampf(way["size"], 0.4, 1.8))
	return now


## Somebody small is hugged lower down, and looks up to somebody tall.
func _fit(now: Dictionary, size: float) -> void:
	var lower := maxf(1.0 - size, 0.0)
	var higher := maxf(size - 1.0, 0.0)
	var spine := _three(now.get("spine", 0.0))
	var neck := _three(now.get("neck", 0.0))
	now["spine"] = [spine[0] + lower * 55.0, spine[1], spine[2]]
	now["neck"] = [neck[0] - higher * 28.0 + lower * 10.0, neck[1], neck[2]]
	for hand: String in ["left_hand", "right_hand"]:
		if now.has(hand):
			var at: Array = now[hand]
			now[hand] = [at[0], at[1] - lower * 0.45 + higher * 0.1, at[2]]


func _three(angle: Variant) -> Array:
	return angle if angle is Array else [angle, 0.0, 0.0]


## The bones a gesture moves by itself, by number.
func _own(bones: Skeleton3D, way: Dictionary) -> Array[int]:
	var found: Array[int] = []
	var wanted := {}
	for key: String in data[way["word"]]["moments"]:
		var bone := _other_side(key) if way["left"] else key
		var side := "left" if "left" in bone else "right"
		if not _is_arm(bone):
			wanted[bone] = true
		elif way["holds"] not in [side, "both"]:
			for part: String in ["arm_", "fore_", "wrist_"]:
				wanted[part + side] = true
	if way["holds"] == "right":
		for part: String in ["arm_right", "fore_right", "wrist_right"]:
			wanted[part] = true
	if data[way["word"]].get("pair", "") == "face":
		wanted["spine"] = true
		wanted["neck"] = true
	for bone in bones.get_bone_count():
		if bones.get_bone_name(bone) in wanted:
			found.append(bone)
	return found


static func is_upper(bone: String) -> bool:
	return bone.get_slice("_", 0) in UPPER


func _is_arm(key: String) -> bool:
	return key.ends_with("_hand") or key.get_slice("_", 0) in ["arm", "fore", "wrist"]


func _other_side(key: String) -> String:
	if "left" in key:
		return key.replace("left", "right")
	return key.replace("right", "left")


func _mirrored(key: String, value: Variant) -> Variant:
	if not value is Array:
		return -value if key == "turn" else value
	if _is_arm(key) and not key.begins_with("wrist"):
		return [-value[0], value[1], value[2]]
	return [value[0], -value[1], -value[2]]


func _kneels(move: Dictionary) -> bool:
	var leg: Variant = move.get("moments", {}).get("leg_left", [[0.0, 0.0]])[0][1]
	return not leg is Array and leg > 60.0


func _doing(model: Node3D) -> String:
	var player := model.get_node_or_null(Moves.PLAYER) as AnimationPlayer
	return player.assigned_animation.get_slice("@", 0) if player != null else ""


func _tall(model: Node3D) -> float:
	return Poser.size_of(People.skeleton(model)) * model.scale.y
