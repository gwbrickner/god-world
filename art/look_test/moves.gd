class_name Moves
extends RefCounted
## What villagers do, as movements that repeat. moves.json has each one as a few moments, in the
## same words as the poses in people.json, and this turns them into ordinary animations: one
## for each size of body, made the first time somebody that size does it, and shared after that.
##
## A movement has its `seconds`, the pose it's `based` on, what it needs in the hands (`with`),
## and `moments`: for each bone or hand a list of [when, how]. When goes from 0 to 1, and the
## last moment leads back to the first. A third value says how it gets there: "even" at one
## speed, "fast" like a blow, "slow" like something thrown up. Without it, it starts and stops
## softly.

const FILE := "res://moves.json"
const EVERY := 1.0 / 20.0
## How long somebody takes to go from one movement to the next.
const BLEND := 0.25
const PLAYER := "Moves"

var data: Dictionary

var _people: Dictionary
var _libraries := {}
var _steps := {}


## `people` is what's in people.json: the poses, and how each body differs.
func _init(people: Dictionary) -> void:
	_people = people
	data = JSON.parse_string(FileAccess.get_file_as_string(FILE))


## Somebody starts doing something, and goes on until they're told something else. `start` is
## how far in they begin. With `still` they stop right there, for a picture.
func play(model: Node3D, doing: String, body: String, start := 0.0, still := false) -> void:
	var player := model.get_node_or_null(PLAYER) as AnimationPlayer
	if player == null:
		player = AnimationPlayer.new()
		player.name = PLAYER
		player.playback_default_blend_time = BLEND
		model.add_child(player)
		if not _libraries.has(body):
			_libraries[body] = AnimationLibrary.new()
		player.add_animation_library("", _libraries[body])
	animation(model, doing, body)
	player.play(doing)
	player.seek(start * player.current_animation_length, true)
	if still:
		player.pause()


## The animation itself. `model` is anybody with that body.
func animation(model: Node3D, doing: String, body: String) -> Animation:
	var library: AnimationLibrary = _libraries.get_or_add(body, AnimationLibrary.new())
	if not library.has_animation(doing):
		library.add_animation(doing, _make(model, doing, body))
	return library.get_animation(doing)


## How many metres somebody that size gets ahead each time the movement repeats. Play it at
## `speed / (metres / seconds)`, and the feet don't slide.
func metres(model: Node3D, doing: String, body: String) -> float:
	animation(model, doing, body)
	return _steps[body + doing]


## Everything that's wrong with a movement, for the check: feet in the ground, a jump at the
## end, or a hand that can't get where it should.
func problems(model: Node3D, doing: String, body: String) -> PackedStringArray:
	var found := PackedStringArray()
	var made := animation(model, doing, body)
	for track in made.get_track_count():
		var last := made.track_get_key_count(track) - 1
		var first: Variant = made.track_get_key_value(track, 0)
		if not first.is_equal_approx(made.track_get_key_value(track, last)):
			found.append("%s jumps at the end" % made.track_get_path(track))
	var bones := People.skeleton(model)
	var always: Dictionary = _people["bodies"].get(body, {})
	for i in 40:
		var now := moment(doing, i / 40.0)
		var poser := Poser.new(bones, now, always)
		var size := Poser.size_of(bones)
		var low := minf(poser.feet[0].x, poser.feet[1].x)
		if now["stands"] and low < -0.03 * size:
			found.append("a foot is %.2f under the ground at %.2f" % [-low, i / 40.0])
		if poser.missed > data[doing].get("misses", 0.05) and body == "adult":
			found.append("a hand misses by %.2f at %.2f" % [poser.missed, i / 40.0])
	return found


## The pose at one moment of a movement.
func moment(doing: String, when: float) -> Dictionary:
	var move: Dictionary = data[doing]
	var now: Dictionary = _people["poses"][move["based"]].duplicate()
	now["stands"] = move.get("stands", true)
	for key: String in move["moments"]:
		now[key] = _between(move["moments"][key], when)
	return now


static func _between(moments: Array, when: float) -> Variant:
	var next := 0
	while next < moments.size() and moments[next][0] <= when:
		next += 1
	var from: Array = moments[next - 1]
	var to: Array = moments[next % moments.size()]
	var began: float = from[0] - (1.0 if next == 0 else 0.0)
	var ends: float = to[0] + (1.0 if next == moments.size() else 0.0)
	var part := (when - began) / maxf(ends - began, 0.0001)
	match to[2] if to.size() > 2 else "":
		"even":
			pass
		"fast":
			part = part * part * part
		"slow":
			part = 1.0 - (1.0 - part) * (1.0 - part)
		_:
			part = smoothstep(0.0, 1.0, part)
	if not from[1] is Array:
		return lerpf(from[1], to[1], part)
	var mixed := []
	for i in (from[1] as Array).size():
		mixed.append(lerpf(from[1][i], to[1][i], part))
	return mixed


func _make(model: Node3D, doing: String, body: String) -> Animation:
	var bones := People.skeleton(model)
	var always: Dictionary = _people["bodies"].get(body, {})
	var path := str(model.get_path_to(bones)) + ":"
	var made := Animation.new()
	made.length = data[doing]["seconds"]
	made.loop_mode = Animation.LOOP_LINEAR
	for bone in bones.get_bone_count():
		made.add_track(Animation.TYPE_ROTATION_3D)
		made.track_set_path(bone, path + bones.get_bone_name(bone))
	var place := made.add_track(Animation.TYPE_POSITION_3D)
	made.track_set_path(place, path + bones.get_bone_name(0))
	var count := ceili(made.length / EVERY)
	var steps: Array[float] = []
	var before: Poser
	for i in count + 1:
		var poser := Poser.new(bones, moment(doing, float(i % count) / count), always)
		var time := made.length * i / count
		for bone in bones.get_bone_count():
			made.rotation_track_insert_key(bone, time, poser.turns[bone])
		made.position_track_insert_key(place, time, poser.hips)
		if before != null:
			var foot := 0 if poser.feet[0].x < poser.feet[1].x else 1
			steps.append(before.feet[foot].y - poser.feet[foot].y)
		before = poser
	# The foot on the ground goes back about as fast all the time, except where the feet change.
	steps.sort()
	_steps[body + doing] = steps[int(steps.size() * 0.6)] * count
	return made
