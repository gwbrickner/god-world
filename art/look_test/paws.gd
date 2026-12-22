class_name Paws
extends SkeletonModifier3D
## Keeps an animal's feet out of the ground while one movement turns into another: it's lifted
## until the lowest foot is on the ground. Then this rests until the next change. On a slope
## Animals.stand_on() leans the whole animal instead.

const NAME := "Paws"

## How far each foot goes ahead of its leg, and behind it.
var toes := Vector2.ZERO
## For the check: how far the lowest foot is from the ground once it's lifted.
var checks := false
var after := 0.0

var _legs: Array[int] = []
var _roots: Array[int] = []
var _left := 0.0


func _ready() -> void:
	var bones := get_skeleton()
	for bone in bones.get_bone_count():
		if bones.get_bone_name(bone).begins_with("leg"):
			_legs.append(bone)
		if bones.get_bone_parent(bone) < 0:
			_roots.append(bone)
	active = _left > 0.0


## It starts something else, and that takes this long.
func bridge(seconds: float) -> void:
	_left = seconds + 0.05
	active = true


func _process_modification_with_delta(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		active = false
	var bones := get_skeleton()
	var low := _lowest(bones)
	if low < 0.0:
		for bone in _roots:
			var at := bones.get_bone_pose_position(bone)
			bones.set_bone_pose_position(bone, at + Vector3.UP * -low)
	if checks:
		after = _lowest(bones)


func _lowest(bones: Skeleton3D) -> float:
	var low := INF
	for leg in _legs:
		for foot in ends(bones, leg, toes):
			low = minf(low, foot.y)
	return low


## A foot's toes and heel, in the model's own space.
static func ends(bones: Skeleton3D, leg: int, reach: Vector2) -> Array[Vector3]:
	var rest := bones.get_bone_global_rest(leg)
	var pose := bones.get_bone_global_pose(leg)
	var turned := pose.basis * rest.basis.inverse()
	var found: Array[Vector3] = []
	for z: float in [reach.x, -reach.y]:
		found.append(pose.origin + turned * Vector3(0.0, -rest.origin.y, z))
	return found
