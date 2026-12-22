extends SkeletonModifier3D
## Keeps somebody's feet on the ground, after their movement has bent the bones. Between two
## movements the feet would dip into it, and on a slope one would float and the other sink.
##
## Without a `ground` it's flat, and this only works while one movement turns into another. With
## one, a function that gives the height at a place in the world, it always works: the hips go
## to the height between the feet, and each leg gets a little longer or shorter.

const Poser := preload("res://client/look/poser.gd")

const NAME := "Feet"
## How much a leg may stretch, up or down.
const STRETCH := 0.3
## How far the ground may lift somebody, in an adult's metres.
const MOST := 0.4
## A foot is that much higher at one end than at the other only on a step, not on a slope.
const STEP := 0.075

var ground := Callable()
## How far the lowest foot was from the ground, and where it is now, for the check.
var before := 0.0
var after := 0.0
## For the check too: how far off a foot is on a slope, from how high it's lifted on flat ground.
var checks := false
var off := 0.0

var _legs: Array[int] = []
var _size := 1.0
var _left := 0.0


func _ready() -> void:
	var bones := get_skeleton()
	_legs = [bones.find_bone("leg_left"), bones.find_bone("leg_right")]
	_size = Poser.size_of(bones)
	active = ground.is_valid()


## Somebody starts something else, and it takes this long.
func bridge(seconds: float) -> void:
	_left = seconds + 0.05
	active = true


## Whoever sits has their feet where the legs hang, and not on the ground.
func rest() -> void:
	_left = 0.0
	active = false


func _process_modification_with_delta(delta: float) -> void:
	var bones := get_skeleton()
	_left -= delta
	if _left <= 0.0 and not ground.is_valid():
		active = false
	var heights: Array[float] = [0.0, 0.0]
	if ground.is_valid():
		for i in 2:
			heights[i] = _under(bones, _legs[i])
	var middle := (heights[0] + heights[1]) * 0.5
	var lift := middle
	var lows: Array[float] = []
	for i in 2:
		lows.append(_sole(bones, _legs[i]).y)
	before = minf(lows[0], lows[1])
	if before < 0.0:
		lift += minf(-before, MOST * _size)
	after = before + lift - middle
	if lift != 0.0:
		bones.set_bone_pose_position(0, bones.get_bone_pose_position(0) + Vector3.UP * lift)
	if heights[0] != heights[1]:
		for i in 2:
			_stretch(bones, _legs[i], middle - heights[i])
	if checks:
		off = 0.0
		for i in 2:
			var foot := _sole(bones, _legs[i])
			var lifted := lows[i] - minf(before, 0.0)
			# Right at the edge of a step, both heights are right.
			var gap := absf(foot.y - _under(bones, _legs[i]) - lifted)
			off = maxf(off, minf(gap, absf(foot.y - heights[i] - lifted) + 0.01))


## Makes a leg longer by this much, measured straight down.
func _stretch(bones: Skeleton3D, leg: int, by: float) -> void:
	var now := bones.get_bone_global_pose(leg).basis.orthonormalized()
	var rest := bones.get_bone_global_rest(leg).basis.orthonormalized()
	var down := (now * rest.inverse() * Vector3.DOWN).dot(Vector3.DOWN)
	if down < 0.5:
		return
	# The bone's own axis that runs along the leg.
	var along := (rest.inverse() * Vector3.UP).abs().max_axis_index()
	var scales := Vector3.ONE
	scales[along] = 1.0 + clampf(by / (Poser.SOLE * _size * down), -STRETCH, STRETCH)
	bones.set_bone_pose_scale(leg, scales)


## A foot's heel and toes.
func _ends(bones: Skeleton3D, leg: int) -> Array[Vector3]:
	var pose := bones.get_bone_global_pose(leg)
	var turned := pose.basis * bones.get_bone_global_rest(leg).basis.inverse()
	var ends: Array[Vector3] = []
	for z: float in [Poser.HEEL, Poser.TOES]:
		ends.append(pose.origin + turned * Vector3(0.0, -Poser.SOLE, z) * _size)
	return ends


## The lowest point of a foot: its heel or its toes.
func _sole(bones: Skeleton3D, leg: int) -> Vector3:
	var ends := _ends(bones, leg)
	return ends[0] if ends[0].y < ends[1].y else ends[1]


## How high the ground is under a foot, next to where the model stands. A foot that's half over
## a step stands on the step.
func _under(bones: Skeleton3D, leg: int) -> float:
	if not ground.is_valid():
		return 0.0
	var ends := _ends(bones, leg)
	var heel := _height(bones, ends[0])
	var toes := _height(bones, ends[1])
	if absf(heel - toes) > STEP * _size:
		return maxf(heel, toes)
	return heel if ends[0].y < ends[1].y else toes


func _height(bones: Skeleton3D, foot: Vector3) -> float:
	var at := bones.to_global(foot)
	return bones.to_local(Vector3(at.x, ground.call(at.x, at.z), at.z)).y
