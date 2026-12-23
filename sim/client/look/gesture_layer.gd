extends SkeletonModifier3D
## Lays one gesture over the movement underneath, and takes itself away again: the bones go over
## to the gesture, and back at its end, from wherever they are. gestures.gd starts it.

const Moves := preload("res://client/look/moves.gd")
const Gestures := preload("res://client/look/gestures.gd")
const Stances := preload("res://client/look/stances.gd")
const StanceLayer := preload("res://client/look/stance_layer.gd")

const NAME := "Gesture"
const ENDS := 0.3
const STOPS := 0.2
## Whoever works puts down a swinging arm first, so it begins no faster than this.
const WORK_STARTS := 0.3
## The same for one that turns all of the body, and from one gesture to the next.
const STOPS_WHOLE := 0.4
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
var _starts := 0.2
var _left := 1.0
var _stops := false
var _held := false
## Where the bones were when this gesture cut off another one.
var _from := {}
var _last := {}
## How each bone was and should have been a moment ago, for _turn().
var _under := {}
var _wanted := {}
var _last_way := {}
var _player: AnimationPlayer
var _lids: Array[Node] = []
var _face: MeshInstance3D
var _smiles := false
var _neck := -1


func _ready() -> void:
	_player = model.get_node_or_null(Moves.PLAYER)
	_neck = get_skeleton().find_bone("neck")
	_lids = model.find_children("lids_lod*", "MeshInstance3D", true, false)
	var faces := model.find_children(StanceLayer.BODY, "MeshInstance3D", true, false)
	_face = null if faces.is_empty() else faces[0]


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
	_starts = maxf(move.get("starts", 0.2), WORK_STARTS if works else 0.0)
	_moves_hips = still and move.get("whole", false)
	_bones.clear()
	for before: Dictionary in [_under, _wanted, _last_way]:
		before.clear()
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
			_left -= delta / (STOPS_WHOLE if _moves_hips else STOPS)
	if other != null and not _together():
		_stops = true
	var length: float = _move["seconds"]
	if _time >= length or _left <= 0.0:
		_finish()
		return
	var much := smoothstep(0.0, _starts, _time)
	much *= smoothstep(0.0, ENDS, length - _time) * smoothstep(0.0, 1.0, _left)
	if _held:
		much = 1.0
	var bones := get_skeleton()
	var frames: Array = _baked["turns"]
	var at := _time / length * (frames.size() - 1)
	var frame := mini(int(at), frames.size() - 2)
	var part := at - frame
	var over := smoothstep(0.0, STOPS_WHOLE, _time)
	_last.clear()
	var stance := Stances.layer_of(model)
	var goes_to_other: bool = stance != null and _move.get("to_other", false)
	for bone in _bones:
		var wanted: Quaternion = frames[frame][bone].slerp(frames[frame + 1][bone], part)
		if goes_to_other and bone == _neck:
			var chest := bones.get_bone_global_rest(bones.get_bone_parent(bone)).basis
			var turn := chest.get_rotation_quaternion()
			wanted = turn.inverse() * stance.looking * turn * wanted
		_turn(bones, bone, wanted, much, over)
	for bone: int in _from:
		if bone not in _bones:
			_turn(bones, bone, bones.get_bone_pose_rotation(bone), 0.0, over)
	if _moves_hips:
		var hips: Vector3 = _baked["hips"][frame].lerp(_baked["hips"][frame + 1], part)
		bones.set_bone_pose_position(0, bones.get_bone_pose_position(0).lerp(hips, much))
	var shut: Array = _move.get("eyes_shut", [2.0, 2.0])
	var glad: Array = _move.get("smile", [2.0, 2.0])
	var share := _time / length
	_smile(
		much * smoothstep(glad[0], glad[0] + 0.1, share) * smoothstep(glad[1], glad[1] - 0.1, share)
	)
	_show_lids(eyes_shut or (_time / length > shut[0] and _time / length < shut[1] and much > 0.5))


func _turn(bones: Skeleton3D, bone: int, wanted: Quaternion, much: float, over: float) -> void:
	var under := bones.get_bone_pose_rotation(bone)
	# The two ways round to the same place: which one is shorter may change while an arm moves.
	# So it's chosen once, and then kept.
	if _under.has(bone):
		under = _same_way(under, _under[bone])
		wanted = _same_way(wanted, _wanted[bone])
	else:
		wanted = _same_way(wanted, under)
	_under[bone] = under
	_wanted[bone] = wanted
	var now := under.slerpni(wanted, much).normalized()
	if bone in _from and over < 1.0:
		if not _last_way.has(bone):
			_last_way[bone] = _from[bone]
		now = _same_way(now, _last_way[bone])
		_last_way[bone] = now
		now = (_from[bone] as Quaternion).slerpni(now, over).normalized()
	bones.set_bone_pose_rotation(bone, now)
	_last[bone] = now


static func _same_way(turn: Quaternion, as_before: Quaternion) -> Quaternion:
	return -turn if turn.dot(as_before) < 0.0 else turn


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
	_smile(0.0)


## On top of what their stance does with their face.
func _smile(much: float) -> void:
	if not Stances.has_mouths or _face == null or (much <= 0.0 and not _smiles):
		return
	_smiles = much > 0.0
	var stance := Stances.layer_of(model)
	var own := stance.smile if stance != null else 0.0
	_face.set_instance_shader_parameter("smile", maxf(own, much if much > 0.03 else 0.0))


func _show_lids(shut: bool) -> void:
	for lids: MeshInstance3D in _lids:
		lids.visible = shut
