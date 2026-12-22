class_name BoneProbe
extends SkeletonModifier3D
## For the checks: remembers how the bones are once every layer has bent them. Godot puts them back
## to the plain movement right after that, so from outside only the movement can be read.

const NAME := "Probe"

var turns: Array[Quaternion] = []
var places: Array[Transform3D] = []


## The one that somebody already has, or a new one after everything else.
static func of(model: Node3D) -> BoneProbe:
	var bones := People.skeleton(model)
	var probe := bones.get_node_or_null(NAME) as BoneProbe
	if probe == null:
		probe = BoneProbe.new()
		probe.name = NAME
		bones.add_child(probe)
	return probe


## One step of time, by hand.
static func step(model: Node3D, seconds: float) -> BoneProbe:
	var probe := of(model)
	var bones := People.skeleton(model)
	var player: AnimationPlayer = model.get_node(Moves.PLAYER)
	bones.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	player.advance(seconds)
	bones.advance(seconds)
	# Otherwise it waits for the end of the frame.
	bones.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)
	return probe


func _process_modification_with_delta(_delta: float) -> void:
	var bones := get_skeleton()
	turns.clear()
	places.clear()
	for bone in bones.get_bone_count():
		turns.append(bones.get_bone_pose_rotation(bone))
		places.append(bones.get_bone_global_pose(bone))
