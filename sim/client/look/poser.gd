extends RefCounted
## Bends a villager's bones. A pose says where a hand reaches (x is the villager's left, z is
## ahead, in metres for an adult) or which way each half of an arm points. Other bones get an
## angle forward, or three: forward, sideways and tilted. So a pose fits every size.
##
## `down`, `up` and `ahead` move the whole body, and `turn` spins it round. With `stands` the
## hips go as high as the legs need, so the lowest foot is always on the ground.

## How high an adult's hips are. Poses are written for that size.
const Poser := preload("res://client/look/poser.gd")

const ADULT_HIPS := 0.3
## An adult's sole: how far below the leg's joint, and from the heel to the toes.
const SOLE := 0.288
const HEEL := -0.055
const TOES := 0.115

var turns: Array[Quaternion] = []
var hips := Vector3.ZERO
## How high each foot is, and how far ahead, for finding out how far a step goes.
var feet: Array[Vector2] = []
## How far the hands stay away from where they should be.
var missed := 0.0

var _bones: Skeleton3D
var _wanted: Dictionary
var _always: Dictionary
var _size: float
var _turned := {}
var _joints := {}


func _init(bones: Skeleton3D, wanted: Dictionary, always: Dictionary) -> void:
	_bones = bones
	_wanted = wanted.duplicate()
	_always = always
	_size = size_of(bones)
	turns.resize(bones.get_bone_count())
	_bend()


## How big somebody is, next to an adult.
static func size_of(bones: Skeleton3D) -> float:
	return bones.get_bone_global_rest(0).origin.y / ADULT_HIPS


static func put(bones: Skeleton3D, wanted: Dictionary, always: Dictionary) -> void:
	var poser := Poser.new(bones, wanted, always)
	for bone in bones.get_bone_count():
		bones.set_bone_pose_rotation(bone, poser.turns[bone])
	bones.set_bone_pose_position(0, poser.hips)


func _bend() -> void:
	_joints[0] = _rest(0) + _offset() * _size
	# The left arm comes last, because it may hold on to what's in the right hand.
	var order := range(_bones.get_bone_count())
	order.sort_custom(func(a: int, b: int) -> bool: return _later(a) < _later(b))
	for bone: int in order:
		var key := _bones.get_bone_name(bone)
		var parent := _bones.get_bone_parent(bone)
		var before: Basis = _turned.get(parent, Basis.IDENTITY)
		if parent >= 0:
			_joints[bone] = _joints[parent] + before * (_rest(bone) - _rest(parent))
		if key.begins_with("arm"):
			_aim(key.trim_prefix("arm_"))
		_turned[bone] = _turn(bone, before)
		var own_rest := _bones.get_bone_global_rest(bone).basis.orthonormalized()
		var parent_rest := Basis.IDENTITY
		if parent >= 0:
			parent_rest = _bones.get_bone_global_rest(parent).basis.orthonormalized()
		var local: Basis = (before * parent_rest).inverse() * (_turned[bone] * own_rest)
		turns[bone] = local.get_rotation_quaternion()
	var turn := Quaternion(Vector3.UP, deg_to_rad(_wanted.get("turn", 0.0)))
	turns[0] = turn * turns[0]
	hips = turn * _joints[0]


## Where the hips go, next to where they are when somebody just stands.
func _offset() -> Vector3:
	var tilt := _angles("hips")
	var lowest := INF
	for side: String in ["left", "right"]:
		var joint := _bones.find_bone("leg_" + side)
		var leg := tilt * _angles("leg_" + side)
		var out := tilt * (_rest(joint) - _rest(0)) / _size
		var heel := out + leg * Vector3(0.0, -SOLE, HEEL)
		var toes := out + leg * Vector3(0.0, -SOLE, TOES)
		lowest = minf(lowest, minf(heel.y, toes.y))
		feet.append(Vector2(minf(heel.y, toes.y), (heel.z + toes.z) * 0.5))
	var place := Vector3(0.0, 0.0, float(_wanted.get("ahead", 0.0)))
	if _wanted.get("stands", false):
		place.y = -SOLE - lowest
	# Heads and shoulders are wide, so whoever lies down lies a little higher.
	place.y += float(_always.get(_wanted.get("lies", ""), 0.0))
	place.y += float(_wanted.get("up", 0.0)) - float(_wanted.get("down", 0.0))
	for i in feet.size():
		feet[i] = Vector2(feet[i].x + ADULT_HIPS + place.y, feet[i].y) * _size
	return place


func _rest(bone: int) -> Vector3:
	return _bones.get_bone_global_rest(bone).origin


func _later(bone: int) -> int:
	var arm := _bones.get_bone_name(bone).ends_with("_left") and _bones.get_bone_parent(bone) > 0
	return bone + (100 if arm else 0)


func _angles(key: String) -> Basis:
	var value: Variant = _wanted.get(key, 0.0)
	var angles: Array = value if value is Array else [value, 0.0, 0.0]
	return Basis.from_euler(
		Vector3(
			deg_to_rad(angles[0] + _always.get(key, 0.0)),
			deg_to_rad(angles[1]),
			deg_to_rad(angles[2])
		)
	)


## How far a bone has turned from its rest, in the model's own space.
func _turn(bone: int, before: Basis) -> Basis:
	var key := _bones.get_bone_name(bone)
	if key.begins_with("arm") or key.begins_with("fore"):
		if not _wanted.has(key):
			return before
		var value: Array = _wanted[key]
		var tip := _bones.find_bone(key.replace("fore", "wrist").replace("arm", "fore"))
		var rest := _rest(tip) - _rest(bone)
		var way := Vector3(value[0], value[1], value[2]).normalized()
		return Basis(Quaternion(rest.normalized(), way))
	# Hands stay level, so a tool points the same way whatever the arm does.
	return _angles(key) if key.begins_with("wrist") else before * _angles(key)


## Says where one arm goes, when a pose only tells where its hand is.
func _aim(side: String) -> void:
	if _wanted.has(side + "_hand"):
		var place: Array = _wanted[side + "_hand"]
		var target := Vector3(place[0], place[1], place[2]) * _size
		missed = maxf(missed, _reach(side, target) / _size)
	elif side == "left" and _wanted.has("left_on_tool"):
		var hand := _bones.find_bone("wrist_right")
		var along: Vector3 = _turned[hand] * Vector3.UP * float(_wanted["left_on_tool"])
		_reach(side, _joints[hand] + along * _size)


## Bends an arm so that its hand gets to a place, or as near as it can. Gives how much is left.
func _reach(side: String, target: Vector3) -> float:
	var rests: Array[Vector3] = []
	for part: String in ["arm_", "fore_", "wrist_"]:
		rests.append(_rest(_bones.find_bone(part + side)))
	var upper := rests[0].distance_to(rests[1])
	var lower := rests[1].distance_to(rests[2])
	var way: Vector3 = target - _joints[_bones.find_bone("arm_" + side)]
	var wanted := way.length()
	var far := clampf(wanted, absf(upper - lower) + 0.001, upper + lower - 0.001)
	way = way.normalized()
	var along := (upper * upper + far * far - lower * lower) / (2.0 * upper * far)
	# Elbows point down and a little outward.
	var out := Vector3(0.7 if side == "left" else -0.7, -1.0, 0.0)
	out = (out - way * out.dot(way)).normalized()
	var elbow := way * along + out * sqrt(maxf(1.0 - along * along, 0.0))
	var rest_of_it := way * far - elbow * upper
	_wanted["arm_" + side] = [elbow.x, elbow.y, elbow.z]
	_wanted["fore_" + side] = [rest_of_it.x, rest_of_it.y, rest_of_it.z]
	return absf(wanted - far)
