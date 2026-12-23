class_name StanceChecks
extends RefCounted
## Checks every stance on every size of body and on top of different movements: nothing jumps, also
## when a stance, a movement or a gesture comes in between, a hand really lies on the other one's
## arm, heads aren't in each other, and afterwards nothing of it is left. moves_show.gd runs it
## without a window.

const UNDER: Array[String] = ["stand", "talk", "walk", "dig", "sit", "mourn", "sleep"]
const STEP := 1.0 / 30.0
## How much more a bone may turn in one step than without a stance, in degrees.
const MORE := 5.0
const HAIR := 0.09
const HEAD := 0.2
const GOES := 3.0
const PAIRS := [["adult", "adult"], ["adult", "elder"], ["adult", "child"], ["child", "elder"]]

var _people: People


func _init(people: People) -> void:
	_people = people


func run(parent: Node3D) -> void:
	for pair: Array in PAIRS:
		for word: String in _people.stances.data:
			if _people.stances.data[word].get("grown", false) and "child" in pair:
				_check_refused(parent, pair, word)
			else:
				_check_pair(parent, pair, word)
	_check_refused(parent, ["adult", "adult"], "")
	_check_left(parent)
	_check_jumps(parent)


## A child is never half of a couple, whoever's asked.
func _check_refused(parent: Node3D, pair: Array, word: String) -> void:
	var one := _place(parent, pair[0], "stand", Vector3.ZERO)
	var other := _place(parent, pair[1], "stand", Vector3(0.0, 0.0, 0.7))
	_people.stances.hold(one, word, other)
	_people.stances.hold(other, word, one)
	for model: Node3D in [one, other]:
		var layer := Stances.layer_of(model)
		if layer != null and layer.word != "":
			push_error("%s: a child is in it" % word)
		model.free()


## When the other one is gone, nobody keeps a hand in the air or a blush.
func _check_left(parent: Node3D) -> void:
	for word: String in _people.stances.data:
		var one := _place(parent, "adult", "stand", Vector3.ZERO)
		var other := _place(parent, "adult", "stand", Vector3(0.4, 0.0, 0.4))
		_people.stances.hold(one, word, other)
		for step in 90:
			BoneProbe.step(one, STEP)
		other.free()
		for step in 120:
			BoneProbe.step(one, STEP)
		var layer := Stances.layer_of(one)
		if layer.blush > 0.0 or layer.smile > 0.0 or _mouth(one) > 0.0:
			push_error("%s: the other one left, and the face stays" % word)
		if layer._arms.now.y + layer._arms.now.z > 0.01:
			push_error("%s: the other one left, and it goes on" % word)
		one.free()


## They stand where they should. After a while heads are apart, and a hand is where it belongs.
func _check_pair(parent: Node3D, pair: Array, word: String) -> void:
	var stances := _people.stances
	var two: Array[Node3D] = []
	for i in 2:
		two.append(_place(parent, pair[i], "stand", Vector3(0.0, 0.0, i)))
	var places := stances.places(word, two[0], two[1])
	for i in 2:
		two[i].position = places[i][0]
		two[i].rotation_degrees.y = places[i][1]
	stances.hold(two[0], word, two[1])
	stances.hold(two[1], "grief" if word == "comfort" else word, two[0])
	var near := INF
	var smiled := 0.0
	var mouth := 0.0
	for step in 360:
		for one in two:
			BoneProbe.step(one, STEP)
		var heads := _head(two[0]).distance_to(_head(two[1]))
		near = minf(near, heads - HEAD * (_size(two[0]) + _size(two[1])))
		smiled = maxf(smiled, Stances.layer_of(two[0]).smile)
		mouth = maxf(mouth, _mouth(two[0]))
	print("stances: %s, %s with %s, heads %.3f apart" % [word, pair[0], pair[1], near])
	if near < -HAIR:
		push_error("%s, %s with %s: heads are %.2f in each other" % [word, pair[0], pair[1], -near])
	if (smiled > 0.5) != (word in ["friend", "couple"]):
		push_error("%s: a smile of %.2f" % [word, smiled])
	if absf(mouth - smiled) > 0.05:
		push_error("%s: a smile of %.2f, and a mouth of %.2f" % [word, smiled, mouth])
	if word == "comfort" and pair == ["adult", "adult"]:
		var off := _hand_off(two[0], two[1])
		print("stances: a hand is %.3f from the arm it lies on" % off)
		if off > 0.03:
			push_error("the hand is %.2f away from the arm" % off)
	for one in two:
		stances.hold(one, "")
		for step in 120:
			BoneProbe.step(one, STEP)
		var layer := Stances.layer_of(one)
		if layer.active or layer.smile > 0.0 or layer.blush > 0.0 or _mouth(one) > 0.0:
			push_error("%s: something of it stays" % word)
	for one in two:
		one.free()


## How much of a mouth is drawn on their face.
func _mouth(model: Node3D) -> float:
	var much: Variant = Stances.layer_of(model)._face.get_instance_shader_parameter("smile")
	return much if much != null else 0.0


## From one stance to the next, over a change of movement and a gesture, on top of everything.
func _check_jumps(parent: Node3D) -> void:
	for body: String in ["adult", "child"]:
		for doing in UNDER:
			var plain := _most(parent, body, doing, false)
			var most := _most(parent, body, doing, true)
			print("stances: %s, %s: %.1f degrees a step, %.1f without" % [body, doing, most, plain])
			if most > plain + MORE:
				push_error("%s, %s: a jump of %.0f degrees" % [body, doing, most])


func _most(parent: Node3D, body: String, doing: String, has_stance: bool) -> float:
	var one := _place(parent, body, doing, Vector3.ZERO)
	var other := _place(parent, "adult", "stand", Vector3(0.5, 0.0, 0.4))
	var before := []
	var most := 0.0
	var words := _people.stances.data.keys() + [""]
	for i in words.size():
		if has_stance:
			_people.stances.hold(one, words[i], other)
		for step in int(GOES / STEP):
			if step == int(1.0 / STEP):
				# From one side to the other, and behind them.
				other.position.x = -other.position.x
			if step == int(2.0 / STEP):
				other.position.z = -other.position.z
			if step == int(1.5 / STEP):
				_people.gestures.play(one, "nod", body)
			var now := BoneProbe.step(one, STEP).turns.duplicate()
			for bone in before.size():
				most = maxf(most, rad_to_deg(now[bone].angle_to(before[bone])))
			before = now
	one.free()
	other.free()
	return most


func _hand_off(one: Node3D, other: Node3D) -> float:
	var hands := People.skeleton(one)
	var arms := People.skeleton(other)
	var bent := BoneProbe.of(one).places
	var theirs_bent := BoneProbe.of(other).places
	var best := INF
	for side: String in ["left", "right"]:
		var hand := hands.to_global(bent[hands.find_bone("wrist_" + side)].origin)
		for theirs: String in ["left", "right"]:
			var from := theirs_bent[arms.find_bone("arm_" + theirs)].origin
			var to := theirs_bent[arms.find_bone("fore_" + theirs)].origin
			var at := Geometry3D.get_closest_point_to_segment(arms.to_local(hand), from, to)
			best = minf(best, absf(arms.to_local(hand).distance_to(at) - StanceLayer.SLEEVE))
	return best


func _head(model: Node3D) -> Vector3:
	var bones := People.skeleton(model)
	var neck := bones.find_bone("neck")
	var turned := (
		BoneProbe.of(model).places[neck] * bones.get_bone_global_rest(neck).affine_inverse()
	)
	var middle := bones.get_bone_global_rest(neck).origin
	return bones.to_global(turned * (middle + Vector3.UP * StanceLayer.HEAD * _size(model)))


func _size(model: Node3D) -> float:
	return Poser.size_of(People.skeleton(model))


func _place(parent: Node3D, body: String, doing: String, at: Vector3) -> Node3D:
	return _people.place(parent, {"size": body, "doing": doing, "with": "none"}, at)
