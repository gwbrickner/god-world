extends SkeletonModifier3D
## Lays a stance over the movement underneath: where the head turns, how the back bends, folded
## arms, a hand on somebody's arm, a blush and a smile. stances.gd says which one.
##
## Nothing here ever jumps, whatever changes: every angle has a Soft of its own that follows what's
## wanted, starts slowly and arrives slowly.

const People := preload("res://client/look/people.gd")
const Moves := preload("res://client/look/moves.gd")
const Stances := preload("res://client/look/stances.gd")
const Poser := preload("res://client/look/poser.gd")

const NAME := "Stance"
## How long it takes to get there, in seconds.
const TAKES := 0.8
const LOOK_TAKES := 0.8
const FACE_TAKES := 0.7
## How far a head turns from the chest, sideways and up or down, in radians.
const MOST_SIDE := 1.05
const MOST_UP := 0.5
## Somebody this far behind can't be looked at, and closer than the first they can.
const BEHIND := Vector2(1.75, 2.3)
## How much of the movement's own nodding stops while they look.
const STEADY := 0.7
## From how far away people still look at each other, for two adults.
const SEES := 5.0
## How far a hand comes from the middle of somebody's upper arm.
const SLEEVE := 0.085
## Arms are too short to fold them, so they get a little longer for it, and to reach somebody.
const LONGER := 1.24
## Where the hands lie when arms are folded, for an adult.
const FOLDED := [Vector3(-0.10, 0.535, 0.185), Vector3(0.10, 0.475, 0.20)]
const SMALL := 0.8
const HEAD := 0.19
const BODY := "body_lod0"
const NOTHING := 0.002


## A value that goes after another one like a weight on a soft spring, without going past it.
class Soft:
	extends RefCounted
	var now := Vector3.ZERO
	var speed := Vector3.ZERO

	func go(to: Vector3, takes: float, delta: float) -> Vector3:
		var stiff := 4.0 / takes
		var off := now - to
		var moved := (speed + stiff * off) * delta
		var fades := exp(-stiff * delta)
		speed = (speed - stiff * moved) * fades
		now = to + (off + moved) * fades
		return now

	func rests() -> bool:
		return now.length() < NOTHING and speed.length() < NOTHING


var model: Node3D
var stances: Stances
var word := ""
var other: Node3D
## The face as it is now. A gesture that smiles adds to it.
var smile := 0.0
var blush := 0.0
## How far the head turns from the chest to look at somebody, for a gesture that goes to them.
var looking := Quaternion.IDENTITY

var _stance := {}
var _then := {}  # the same, while they look
var _time := 0.0
var _player: AnimationPlayer
var _face: MeshInstance3D
var _doing := ""
var _leaves := {}
var _checks_in := 0.0
var _spine := Soft.new()
var _neck := Soft.new()
var _look := Soft.new()  # sideways, up, and how much
var _arms := Soft.new()  # folded, the left hand on somebody, the right one
var _warm := Soft.new()  # blush and smile
var _touched := Vector3.ZERO
var _shown := Vector2(-1.0, -1.0)
var _bone := {}


func _ready() -> void:
	_player = model.get_node_or_null(Moves.PLAYER)
	var found := model.find_children(BODY, "MeshInstance3D", true, false)
	_face = null if found.is_empty() else found[0]
	var bones := get_skeleton()
	for bone in bones.get_bone_count():
		_bone[bones.get_bone_name(bone)] = bone


func hold(new_word: String, stance: Dictionary, new_other: Node3D) -> void:
	if new_word == word and new_other == other:
		return
	word = new_word
	_stance = stance
	_then = stance.merged(stance.get("then", {}), true)
	other = new_other
	if other != null:
		# The two of them look at each other at the same moments.
		var theirs := Stances.layer_of(other)
		if theirs != null and theirs.other == model:
			_time = theirs._time
	active = true


func _process_modification_with_delta(delta: float) -> void:
	if _player != null and not _player.is_playing():
		delta = 0.0
	_time += delta
	_checks_in -= delta
	var doing := str(_player.assigned_animation) if _player != null else ""
	if doing != _doing or _checks_in <= 0.0:
		_doing = doing
		_checks_in = 0.5
		_leaves = stances.leaves(model, doing)
	if other != null and not (is_instance_valid(other) and other.is_inside_tree()):
		other = null
	var bones := get_skeleton()
	var there := _seen(bones)
	var looks := there != Vector3.ZERO and _is_looking()
	var now: Dictionary = _then if looks else _stance
	var takes := TAKES * float(_stance.get("slow", 1.0))
	var side := signf(there.x) if there != Vector3.ZERO else 0.0
	var bends: bool = _leaves["body"]
	var neck := _angles(now, "neck")
	neck.z -= side * deg_to_rad(now.get("to", 0.0))
	if not looks:
		neck.y -= side * deg_to_rad(now.get("away", 0.0))
	_spine.go(_angles(now, "spine") if bends else Vector3.ZERO, takes, delta)
	_neck.go(neck if bends else Vector3.ZERO, takes, delta)
	_bend(bones, "spine", _spine.now)
	_turn_head(bones, there, looks, delta)
	_move_arms(bones, takes, delta)
	_show_face(now, delta)
	if (
		word == ""
		and [_spine, _neck, _look, _arms, _warm].all(func(soft: Soft) -> bool: return soft.rests())
	):
		looking = Quaternion.IDENTITY
		active = false


## Where the other one's head is, from this one's eyes and in this one's own space. ZERO when
## there's nobody to look at.
func _seen(bones: Skeleton3D) -> Vector3:
	if other == null or not _leaves["eyes"]:
		return Vector3.ZERO
	var from := _head(bones)
	var to := bones.to_local(People.skeleton(other).to_global(_head(People.skeleton(other))))
	return to - from if from.distance_to(to) < SEES else Vector3.ZERO


static func _head(bones: Skeleton3D) -> Vector3:
	var pose := bones.get_bone_global_pose(bones.find_bone("neck"))
	return pose.origin + Vector3.UP * HEAD * Poser.size_of(bones)


## Now and then, and never quite as long as the last time.
func _is_looking() -> bool:
	if not _stance.has("looks"):
		return false
	var every: float = _stance["every"]
	var at := _time / every
	if _stance.get("in_turn", false) and model.get_instance_id() < other.get_instance_id():
		at += 0.5
	var uneven := 0.75 + 0.5 * fposmod(sin(floorf(at) * 12.9898) * 43758.5453, 1.0)
	return fposmod(at, 1.0) < float(_stance["looks"]) * uneven


func _turn_head(bones: Skeleton3D, there: Vector3, looks: bool, delta: float) -> void:
	var chest := _turned(bones, "spine")
	var goal := Vector3(_look.now.x, _look.now.y, 0.0)
	if looks:
		var way := (chest.inverse() * there).normalized()
		var side := atan2(way.x, way.z)
		var much := 1.0 - smoothstep(BEHIND.x, BEHIND.y, absf(side))
		goal = Vector3(
			clampf(side, -MOST_SIDE, MOST_SIDE),
			clampf(asin(way.y), -MOST_UP, MOST_UP),
			much * float(_stance.get("gaze", 1.0))
		)
		if _look.now.z < 0.02:
			# It hasn't turned yet, so it may start towards the right side at once.
			_look.now = Vector3(goal.x, goal.y, _look.now.z)
	elif _look.now.z < 0.02:
		goal = Vector3.ZERO
		_look.now = Vector3(0.0, 0.0, _look.now.z)
	_look.go(goal, LOOK_TAKES * (1.0 if looks else 1.4), delta)
	var much := clampf(_look.now.z, 0.0, 1.0)
	var own := chest.inverse() * _turned(bones, "neck")
	looking = Quaternion.from_euler(Vector3(-_look.now.y, _look.now.x, 0.0) * much)
	own = own.slerp(Quaternion.IDENTITY, much * STEADY)
	var extra := Quaternion.from_euler(_neck.now)
	_set_turned(bones, "neck", chest * looking * own * extra)


func _move_arms(bones: Skeleton3D, takes: float, delta: float) -> void:
	var free: Dictionary = _leaves["hands"]
	var folds: bool = _stance.get("folded", false) and free["left"] and free["right"]
	var goal := Vector3(1.0 if folds and _leaves["stands"] else 0.0, 0.0, 0.0)
	if _stance.get("hand", false) and other != null:
		var side := "left" if _arms.now.y > _arms.now.z else "right"
		if maxf(_arms.now.y, _arms.now.z) < 0.02:
			side = "left" if bones.to_local(other.global_position).x > 0.0 else "right"
		var at := _arm_of(other, bones)
		if free[side] and _can_reach(bones, side, at):
			goal[1 if side == "left" else 2] = 1.0
			if maxf(_arms.now.y, _arms.now.z) < 0.02:
				_touched = at
			_touched = _touched.lerp(at, 1.0 - exp(-8.0 * delta))
	_arms.go(goal, takes, delta)
	for i in 2:
		var side: String = ["left", "right"][i]
		if _arms.now.x > NOTHING:
			var at: Vector3 = FOLDED[i] * Poser.size_of(bones)
			var hips := bones.get_bone_global_rest(_bone["spine"]).origin
			at = (
				bones.get_bone_global_pose(_bone["spine"]).origin
				+ _turned(bones, "spine") * (at - hips)
			)
			_lay_hand(bones, side, at, minf(_arms.now.x, 1.0))
		if _arms.now[i + 1] > NOTHING:
			_lay_hand(bones, side, _touched, minf(_arms.now[i + 1], 1.0))


## The middle of the upper arm that's closest, or of the forearm for somebody small.
func _arm_of(them: Node3D, bones: Skeleton3D) -> Vector3:
	var theirs := People.skeleton(them)
	var best := Vector3.INF
	var from := bones.get_bone_global_pose(_bone["neck"]).origin
	var is_small := Poser.size_of(bones) < SMALL * Poser.size_of(theirs)
	for side: String in ["left", "right"]:
		var from_bone := theirs.find_bone(("fore_" if is_small else "arm_") + side)
		var to_bone := theirs.find_bone(("wrist_" if is_small else "fore_") + side)
		var upper := theirs.get_bone_global_pose(from_bone).origin
		var lower := theirs.get_bone_global_pose(to_bone).origin
		var at := bones.to_local(theirs.to_global(upper.lerp(lower, 0.45)))
		if at.distance_to(from) < best.distance_to(from):
			best = at
	var out := from - best
	out.y = 0.0
	return best + out.normalized() * SLEEVE * Poser.size_of(theirs)


func _long(bones: Skeleton3D, side: String) -> Vector2:
	var rests: Array[Vector3] = []
	for part: String in ["arm_", "fore_", "wrist_"]:
		rests.append(bones.get_bone_global_rest(_bone[part + side]).origin)
	return Vector2(rests[0].distance_to(rests[1]), rests[1].distance_to(rests[2]))


func _can_reach(bones: Skeleton3D, side: String, at: Vector3) -> bool:
	var long := _long(bones, side)
	var shoulder := bones.get_bone_global_pose(_bone["arm_" + side]).origin
	return shoulder.distance_to(at) < (long.x + long.y) * LONGER


## Bends an arm so that its hand lies somewhere, as far as it reaches.
func _lay_hand(bones: Skeleton3D, side: String, at: Vector3, much: float) -> void:
	var long := _long(bones, side)
	var shoulder := bones.get_bone_global_pose(_bone["arm_" + side]).origin
	var way := at - shoulder
	# A little bent, also when it's far.
	var stretch := clampf(way.length() / (long.x + long.y) * 1.04, 1.0, LONGER)
	long *= stretch
	var far := clampf(way.length(), absf(long.x - long.y) + 0.001, long.x + long.y - 0.001)
	way = way.normalized()
	var along := (long.x * long.x + far * far - long.y * long.y) / (2.0 * long.x * far)
	var out := Vector3(0.7 if side == "left" else -0.7, -1.0, 0.0)
	out = (out - way * out.dot(way)).normalized()
	var elbow := way * along + out * sqrt(maxf(1.0 - along * along, 0.0))
	_aim(bones, "arm_" + side, "fore_" + side, elbow, much)
	_aim(bones, "fore_" + side, "wrist_" + side, way * far - elbow * long.x, much)
	bones.set_bone_pose_scale(_bone["arm_" + side], Vector3.ONE * lerpf(1.0, stretch, much))


func _aim(bones: Skeleton3D, bone: String, tip: String, way: Vector3, much: float) -> void:
	var from := bones.get_bone_global_rest(_bone[bone]).origin
	var rest := bones.get_bone_global_rest(_bone[tip]).origin - from
	var before := bones.get_bone_pose_rotation(_bone[bone])
	_set_turned(bones, bone, Quaternion(rest.normalized(), way.normalized()))
	var wanted := bones.get_bone_pose_rotation(_bone[bone])
	bones.set_bone_pose_rotation(_bone[bone], before.slerp(wanted, much))


func _show_face(now: Dictionary, delta: float) -> void:
	var eyes: bool = _leaves["eyes"]
	var goal := Vector3(now.get("blush", 0.0), now.get("smile", 0.0) if eyes else 0.0, 0.0)
	if other == null:
		goal = Vector3.ZERO
	_warm.go(goal, FACE_TAKES, delta)
	blush = _warm.now.x if _warm.now.x > 0.01 else 0.0
	smile = _warm.now.y if _warm.now.y > 0.03 else 0.0
	var wanted := Vector2(blush, smile)
	if _face != null and not wanted.is_equal_approx(_shown):
		_shown = wanted
		_face.set_instance_shader_parameter("blush", clampf(blush, 0.0, 1.0))
		if Stances.has_mouths:
			_face.set_instance_shader_parameter("smile", clampf(smile, 0.0, 1.0))


func _angles(now: Dictionary, bone: String) -> Vector3:
	var angles: Array = now.get(bone, [0, 0, 0])
	return Vector3(angles[0], angles[1], angles[2]) * PI / 180.0


func _bend(bones: Skeleton3D, bone: String, angles: Vector3) -> void:
	_set_turned(bones, bone, _turned(bones, bone) * Quaternion.from_euler(angles))


## How far a bone has turned from its rest, in the model's own space.
func _turned(bones: Skeleton3D, bone: String) -> Quaternion:
	var pose := bones.get_bone_global_pose(_bone[bone]).basis.get_rotation_quaternion()
	return pose * bones.get_bone_global_rest(_bone[bone]).basis.get_rotation_quaternion().inverse()


func _set_turned(bones: Skeleton3D, bone: String, turned: Quaternion) -> void:
	var number: int = _bone[bone]
	var parent := bones.get_bone_parent(number)
	var above := bones.get_bone_global_pose(parent).basis.get_rotation_quaternion()
	var rest := bones.get_bone_global_rest(number).basis.get_rotation_quaternion()
	bones.set_bone_pose_rotation(number, (above.inverse() * turned * rest).normalized())
