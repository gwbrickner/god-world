extends SkeletonModifier3D
## Lays one gesture over the movement underneath, and takes itself away again: the bones go over
## to the gesture, and back at its end, from wherever they are. gestures.gd starts it.

const Moves := preload("res://client/look/moves.gd")
const Gestures := preload("res://client/look/gestures.gd")

const NAME := "Gesture"
const ENDS := 0.3
const STOPS := 0.2
## How much farther than they should be two people may be before both let go.
const LEAVES := 0.45

## Who makes the gesture.
var model: Node3D
## Whom it's done with. When they're gone or walk away, it ends.
var other: Node3D
var near := 0.0
## Whether their eyes are shut anyway.
var eyes_shut := false

var _baked := {}
var _move := {}
var _bones: Array[int] = []
var _moves_hips := false
var _time := 0.0
var _left := 1.0
var _stops := false
var _held := false
## Where the bones were when this gesture cut off another one.
var _from := {}
var _last := {}
var _player: AnimationPlayer
var _lids: Array[Node] = []


func _ready() -> void:
	_player = model.get_node_or_null(Moves.PLAYER)
	_lids = model.find_children("lids_lod*", "MeshInstance3D", true, false)


## `works` is for somebody with a tool in their hands: they stop, and all of the upper body is
## the gesture's. `still` for somebody on their feet who isn't going anywhere.
func start(baked: Dictionary, move: Dictionary, works: bool, still: bool) -> void:
	_from = _last.duplicate() if active and not _last.is_empty() else {}
	_baked = baked
	_move = move
	_time = 0.0
	_left = 1.0
	_stops = false
	_held = false
	_moves_hips = still and move.get("whole", false)
	_bones.clear()
	var bones := get_skeleton()
	for bone in bones.get_bone_count():
		var upper := Gestures.is_upper(bones.get_bone_name(bone))
		var own: bool = bone in baked["own"]
		if (upper and (own or works)) or (_moves_hips and not upper):
			_bones.append(bone)
	active = true


func stop() -> void:
	_stops = true


## Stays at one moment, for a picture.
func hold(at: float) -> void:
	_time = at * float(_move["seconds"])
	_held = true


func _process_modification_with_delta(delta: float) -> void:
	# When the movement is paused, this is too.
	if not _held and (_player == null or _player.is_playing()):
		_time += delta
		if _stops:
			_left -= delta / STOPS
	if other != null and not _together():
		_stops = true
	var length: float = _move["seconds"]
	if _time >= length or _left <= 0.0:
		_finish()
		return
	var much := smoothstep(0.0, _move.get("starts", 0.2), _time)
	much *= smoothstep(0.0, ENDS, length - _time) * smoothstep(0.0, 1.0, _left)
	if _held:
		much = 1.0
	var bones := get_skeleton()
	var frames: Array = _baked["turns"]
	var at := _time / length * (frames.size() - 1)
	var frame := mini(int(at), frames.size() - 2)
	var part := at - frame
	var over := smoothstep(0.0, STOPS, _time)
	_last.clear()
	for bone in _bones:
		var wanted: Quaternion = frames[frame][bone].slerp(frames[frame + 1][bone], part)
		_turn(bones, bone, wanted, much, over)
	for bone: int in _from:
		if bone not in _bones:
			_turn(bones, bone, bones.get_bone_pose_rotation(bone), 0.0, over)
	if _moves_hips:
		var hips: Vector3 = _baked["hips"][frame].lerp(_baked["hips"][frame + 1], part)
		bones.set_bone_pose_position(0, bones.get_bone_pose_position(0).lerp(hips, much))
	var shut: Array = _move.get("eyes_shut", [2.0, 2.0])
	_show_lids(eyes_shut or (_time / length > shut[0] and _time / length < shut[1] and much > 0.5))


func _turn(bones: Skeleton3D, bone: int, wanted: Quaternion, much: float, over: float) -> void:
	var now := bones.get_bone_pose_rotation(bone).slerp(wanted, much)
	if bone in _from and over < 1.0:
		now = (_from[bone] as Quaternion).slerp(now, over)
	bones.set_bone_pose_rotation(bone, now)
	_last[bone] = now


func _together() -> bool:
	if not is_instance_valid(other) or not other.is_inside_tree():
		other = null
		return false
	return model.global_position.distance_to(other.global_position) <= near


func _finish() -> void:
	active = false
	other = null
	_last.clear()
	_from.clear()
	_show_lids(eyes_shut)


func _show_lids(shut: bool) -> void:
	for lids: MeshInstance3D in _lids:
		lids.visible = shut
