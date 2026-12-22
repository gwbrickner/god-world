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
##
## `away` is how far they stand from what they work at, for an adult: from the bark of a tree, and
## from the middle of anything else. `lies` says what they lie on, their "side" or their "back".
## `grown` isn't for children. With `leans`, a long tool is carried level beside the hip, where
## it stays out of the clothes: `leans` in people.json says how far each one leans forward.

const People := preload("res://client/look/people.gd")
const GestureLayer := preload("res://client/look/gesture_layer.gd")
const Poser := preload("res://client/look/poser.gd")
const Feet := preload("res://client/look/feet.gd")

const FILE := "res://client/look/moves.json"
const EVERY := 1.0 / 20.0
## How long somebody takes to go from one movement to the next.
const BLEND := 0.25
## Lying down, sitting and kneeling are farther away from standing.
const SLOW_BLEND := 0.5
## What somebody does when nobody knows a movement for it.
const QUIET := "stand"
## The highest seat that legs have to be stretched out for, in an adult's metres, and how far
## above the seat the joints of the legs are.
const LOW_SEAT := 0.23
const SITS := 0.06
## A movement's name with this and a number after it: the right hand leans that far forward.
const LEANS := "@leans"
## The fastest a walk is played: beyond that, legs are a blur.
const FASTEST := 2.0
const PLAYER := "Moves"

var data: Dictionary

var _people: Dictionary
var _libraries := {}
var _steps := {}
var _unknown := {}


## `people` is what's in people.json: the poses, and how each body differs.
func _init(people: Dictionary) -> void:
	_people = people
	data = JSON.parse_string(FileAccess.get_file_as_string(FILE))


## Somebody starts doing something, and goes on until they're told something else. `start` is
## how far in they begin. With `still` they stop right there, for a picture. `seat` is how high
## what they sit on is, in metres: 0 is the ground.
func play(
	model: Node3D, wanted: String, body: String, start := 0.0, still := false, seat := 1.0
) -> void:
	var doing := known(wanted, body)
	var player := model.get_node_or_null(PLAYER) as AnimationPlayer
	if player == null:
		player = AnimationPlayer.new()
		player.name = PLAYER
		player.playback_default_blend_time = BLEND
		model.add_child(player)
		if not _libraries.has(body):
			_libraries[body] = AnimationLibrary.new()
		player.add_animation_library("", _libraries[body])
		var feet := Feet.new()
		feet.name = Feet.NAME
		People.skeleton(model).add_child(feet)
	var name := _seated(doing, seat / Poser.size_of(People.skeleton(model)))
	name += _leaning(model, doing)
	var before := player.current_animation
	if before == name:
		return
	if LEANS in before + name and before.get_slice("@", 0) == doing:
		# The same step goes on, only with something else in the hand.
		start = player.current_animation_position / player.current_animation_length
	var slow := before != "" and _height(before) != _height(name)
	animation(model, name, body)
	player.speed_scale = 1.0
	var blend := SLOW_BLEND if slow else BLEND
	player.play(name, blend)
	var feet: Feet = People.skeleton(model).get_node(Feet.NAME)
	if "seat" in [_height(name), _height(before) if before else ""]:
		feet.rest()
	elif before and not still:
		feet.bridge(blend)
	player.seek(start * player.current_animation_length, true)
	_shut_eyes(model, data[doing])
	if still:
		player.pause()


## Asleep, ill and mourning their eyes are shut. A gesture ends when they lie down.
func _shut_eyes(model: Node3D, move: Dictionary) -> void:
	var shut: bool = move.get("eyes_shut", false)
	for lids: MeshInstance3D in model.find_children("lids_lod*", "MeshInstance3D", true, false):
		lids.visible = shut
	var layer := People.skeleton(model).get_node_or_null(GestureLayer.NAME) as GestureLayer
	if layer != null:
		layer.eyes_shut = shut
		if move.has("lies"):
			layer.stop()


## The movement for a word. If there's none, they stand there quietly, and the log says so once.
## Children also just stand when it's something for grown-ups.
func known(doing: String, body := "adult") -> String:
	if data.has(doing):
		return QUIET if data[doing].get("grown", false) and "child" in body else doing
	if not _unknown.has(doing):
		_unknown[doing] = true
		push_warning("There's no movement for '%s'" % doing)
	return QUIET


## Lets somebody walk or carry at a speed in metres a second, so that their feet don't slide.
## In fast time they'd have to run like a wheel, so from some speed on their feet do slide.
func pace(model: Node3D, doing: String, body: String, speed: float) -> void:
	doing = known(doing, body)
	play(model, doing, body)
	var own := metres(model, doing, body) * model.scale.y / float(data[doing]["seconds"])
	(model.get_node(PLAYER) as AnimationPlayer).speed_scale = clampf(speed / own, 0.3, FASTEST)


## On a low seat or on the ground legs lie farther ahead, in steps of 5 centimetres. Each step
## is an animation of its own, "sit@0.05".
func _seated(doing: String, seat: float) -> String:
	if data[doing]["based"] != "sit" or seat >= LOW_SEAT:
		return doing
	return "%s@%.2f" % [doing, snappedf(maxf(seat, 0.0), 0.05)]


## What's added to the name of a movement while they hold something that has to lean.
func _leaning(model: Node3D, doing: String) -> String:
	if not data[doing].get("leans", false):
		return ""
	for tool: String in _people["leans"]:
		for mesh: MeshInstance3D in model.find_children(
			tool + "_lod*", "MeshInstance3D", true, false
		):
			if mesh.visible:
				return LEANS + str(_people["leans"][tool])
	return ""


## How far down somebody is: standing, on their knees, sitting or lying.
func _height(doing: String) -> String:
	var move: Dictionary = data[doing.get_slice("@", 0)]
	if not move.get("stands", true):
		return move.get("lies", "seat")
	var leg: Variant = move["moments"].get("leg_left", [[0.0, 0.0]])[0][1]
	return "knees" if not leg is Array and leg > 60.0 else "feet"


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


## Where the ground is, for somebody on a hill: a function that gives the height at x and z.
func stand_on(model: Node3D, ground: Callable) -> void:
	var feet: Feet = People.skeleton(model).get_node_or_null(Feet.NAME)
	if feet == null:
		return
	feet.ground = ground
	feet.active = ground.is_valid()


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
func moment(name: String, when: float) -> Dictionary:
	var move: Dictionary = data[name.get_slice("@", 0)]
	var now: Dictionary = _people["poses"][move["based"]].duplicate()
	now["stands"] = move.get("stands", true)
	now["lies"] = move.get("lies", "")
	for key: String in move["moments"]:
		now[key] = between(move["moments"][key], when)
	if LEANS in name:
		now["wrist_right"] = float(name.get_slice(LEANS, 1))
	elif "@" in name:
		var seat := float(name.get_slice("@", 1))
		var least := rad_to_deg(acos(clampf((seat + SITS) / Poser.SOLE, 0.05, 1.0)))
		for leg: String in ["leg_left", "leg_right"]:
			now[leg] = minf(now[leg], -least)
		# Heels are thick, so on the ground they lift the legs.
		now["up"] = SITS * (1.0 - seat / LOW_SEAT)
	return now


static func between(moments: Array, when: float) -> Variant:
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
	made.length = data[doing.get_slice("@", 0)]["seconds"]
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
