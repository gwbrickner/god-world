class_name GestureChecks
extends RefCounted
## Checks every gesture on every size of body and on top of different movements: nothing jumps,
## also when it's cut off, feet stay out of the ground, and afterwards everybody is back in what
## they were doing. moves_show.gd runs it without a window.

const UNDER: Array[String] = ["stand", "walk", "carry", "chop", "gather", "plant", "sit", "talk"]
const STEP := 1.0 / 30.0
## How much faster a bone may turn with gestures than without them. A change of movement is a
## little faster or slower depending on the moment it comes.
const FASTER := 1.2
## How far two heads may be in each other, for an adult: hair is soft.
const HAIR := 0.09
const HEAD_UP := 0.19
const HEAD := 0.2
const PAIRS := [
	["adult", "adult"],
	["adult", "elder"],
	["adult", "child"],
	["adult", "small_child"],
	["elder", "child"],
	["child", "small_child"],
]

var _people: People
var _before := []
var _worst := 0.0
var _worst_is := ""


func _init(people: People) -> void:
	_people = people


func run(parent: Node3D, bodies: Array[String]) -> void:
	var one := _place(parent, "adult")
	_people.gestures.play(one, "juggle", "adult")
	if People.skeleton(one).has_node(GestureLayer.NAME):
		push_error("an unknown gesture has to do nothing")
	one.free()
	for body in bodies:
		var usual := _without(parent, body)
		_worst = 0.0
		var low := 0.0
		for doing in UNDER:
			var model := _place(parent, body)
			_people.moves.play(model, doing, body, 0.3)
			for word: String in _people.gestures.data:
				if _is_for(word, [body]):
					low = minf(low, _once(model, word, body, doing))
				else:
					_check_refused(model, word, body)
			model.free()
		print(
			(
				"gestures: %s, a bone turns %.0f degrees in a step at most (%s)"
				% [body, _worst, _worst_is]
			)
		)
		print("gestures: %s, feet at %.3f" % [body, low])
		print("gestures: %s, %.0f degrees without any" % [body, usual])
		if _worst > usual * FASTER:
			push_error("%s: a jump of %.0f degrees in %s" % [body, _worst, _worst_is])
		_check_slope(parent, body)
		if low < -0.02:
			push_error("%s: a foot is %.3f under the ground" % [body, -low])
	for pair: Array in PAIRS:
		_check_pair(parent, pair)


## Some gestures are only for adults and elders.
func _is_for(word: String, bodies: Array) -> bool:
	var has_child := bodies.any(func(body: String) -> bool: return "child" in body)
	return not (has_child and _people.gestures.data[word].get("grown", false))


func _check_refused(model: Node3D, word: String, body: String, other: Node3D = null) -> void:
	_people.gestures.stop(model)
	_people.gestures.play(model, word, body, other)
	var layer := People.skeleton(model).get_node_or_null(GestureLayer.NAME) as GestureLayer
	if layer != null and layer.active:
		push_error("%s: %s isn't for children" % [body, word])


## The most a bone turns in one step when somebody only goes from one movement to another.
func _without(parent: Node3D, body: String) -> float:
	_worst = 0.0
	for doing in UNDER:
		var model := _place(parent, body)
		_before = []
		for next: String in [doing, "stand" if doing != "stand" else "talk", doing]:
			_people.moves.play(model, next, body)
			_go_on(model, 1.0, "")
		model.free()
	return _worst


## Somebody makes a gesture and lets it end. Then they start it again and are cut off: by another
## gesture, by stopping and by something else to do.
func _once(model: Node3D, word: String, body: String, doing: String) -> float:
	var layer := func() -> GestureLayer: return People.skeleton(model).get_node(GestureLayer.NAME)
	var length: float = _people.gestures.data[word]["seconds"]
	_before = []
	_people.gestures.play(model, word, body)
	var low := _go_on(model, length + 0.1, "%s while they %s" % [word, doing])
	if layer.call().active:
		push_error("%s: %s doesn't end" % [body, word])
	_people.gestures.play(model, word, body)
	low = minf(low, _go_on(model, length * 0.4, word))
	_people.gestures.play(model, "wave" if word != "wave" else "shrug", body)
	low = minf(low, _go_on(model, 0.4, "%s cut off by another" % word))
	_people.gestures.stop(model)
	low = minf(low, _go_on(model, 0.3, "%s stopped" % word))
	if layer.call().active:
		push_error("%s: %s doesn't stop" % [body, word])
	_people.gestures.play(model, word, body)
	low = minf(low, _go_on(model, length * 0.5, word))
	_people.moves.play(model, "stand" if doing != "stand" else "talk", body)
	low = minf(low, _go_on(model, length * 0.5 + 0.1, "%s with something else to do" % word))
	_people.moves.play(model, doing, body)
	low = minf(low, _go_on(model, 0.6, doing))
	return low


func _go_on(model: Node3D, seconds: float, what: String) -> float:
	var bones := People.skeleton(model)
	var player: AnimationPlayer = model.get_node(Moves.PLAYER)
	var feet: Feet = bones.get_node(Feet.NAME)
	bones.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var low := 0.0
	for i in ceili(seconds / STEP):
		player.advance(STEP)
		bones.advance(STEP)
		# Otherwise it waits for the end of the frame.
		bones.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)
		if feet.active:
			low = minf(low, feet.after)
		var now := []
		for bone in bones.get_bone_count():
			now.append(bones.get_bone_pose_rotation(bone))
		for bone in _before.size():
			var turned := rad_to_deg(now[bone].angle_to(_before[bone]))
			if turned > _worst:
				_worst = turned
				_worst_is = "%s, %s" % [what, bones.get_bone_name(bone)]
		_before = now
	return low


## The ones that use the legs, on a slope of 20 degrees, facing every way.
func _check_slope(parent: Node3D, body: String) -> void:
	var off := 0.0
	var who := ""
	for word: String in _people.gestures.data:
		if not _people.gestures.data[word].get("whole", false):
			continue
		if not _is_for(word, [body]):
			continue
		var model := _place(parent, body)
		var feet: Feet = People.skeleton(model).get_node(Feet.NAME)
		feet.checks = true
		_people.moves.stand_on(
			model, func(x: float, _z: float) -> float: return x * tan(deg_to_rad(20.0))
		)
		for i in 8:
			model.rotation_degrees.y = 45.0 * i
			_people.gestures.play(model, word, body)
			for part in 10:
				_go_on(model, float(_people.gestures.data[word]["seconds"]) / 10.0, word)
				if feet.off > off:
					off = feet.off
					who = word
		model.free()
	print("gestures: %s on a slope, a foot is off by %.3f (%s)" % [body, off, who])
	if off > 0.035:
		push_error("%s, %s: a foot is off by %.2f on a slope" % [body, who, off])


## Two people stand where they should for it. Their heads mustn't be in each other, and when one
## leaves, the other lets go.
func _check_pair(parent: Node3D, pair: Array) -> void:
	for word: String in _people.gestures.data:
		if not _people.gestures.data[word].has("pair"):
			continue
		if not _is_for(word, pair):
			var grown := _place(parent, pair[0])
			var child := _place(parent, pair[1])
			_check_refused(grown, word, pair[0], child)
			_check_refused(child, word, pair[1], grown)
			grown.free()
			child.free()
			continue
		var two: Array[Node3D] = [_place(parent, pair[0]), _place(parent, pair[1])]
		two[1].position.z = 1.0
		var places := _people.gestures.places(word, two[0], two[1])
		for i in 2:
			two[i].position = places[i][0]
			two[i].rotation_degrees.y = places[i][1]
			_people.gestures.play(two[i], word, pair[i], two[1 - i])
		var size := (
			(Poser.size_of(People.skeleton(two[0])) + Poser.size_of(People.skeleton(two[1]))) * 0.5
		)
		var near := INF
		for i in 14:
			for k in 2:
				_before = []
				_go_on(two[k], 0.1, word)
			near = minf(near, _head(two[0]).distance_to(_head(two[1])) - HEAD * 2.0 * size)
		print("gestures: %s, %s with %s, heads %.3f apart" % [word, pair[0], pair[1], near])
		if near < -HAIR * size:
			push_error(
				"%s, %s with %s: heads are %.2f in each other" % [word, pair[0], pair[1], -near]
			)
		two[1].position.z += 1.5
		_go_on(two[0], 0.4, word)
		if (People.skeleton(two[0]).get_node(GestureLayer.NAME) as GestureLayer).active:
			push_error("%s: the other one left, and it goes on" % word)
		for one in two:
			one.free()


func _head(model: Node3D) -> Vector3:
	var bones := People.skeleton(model)
	var neck := bones.find_bone("neck")
	var turned := (
		bones.get_bone_global_pose(neck) * bones.get_bone_global_rest(neck).affine_inverse()
	)
	var middle := bones.get_bone_global_rest(neck).origin
	return bones.to_global(turned * (middle + Vector3.UP * HEAD_UP * Poser.size_of(bones)))


func _place(parent: Node3D, body: String) -> Node3D:
	return _people.place(parent, {"size": body, "doing": "stand"}, Vector3.ZERO)
