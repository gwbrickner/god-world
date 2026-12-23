extends RefCounted
## How animals move, like moves.gd for villagers. animal_moves.json has what all with "four" legs
## and all with "two" do, and then what's different for one kind or only that kind does.
##
## A movement has its `seconds` and its `moments`, like in moves.json: an angle forward for each
## bone, or three. `up`, `ahead` and `down` move the whole animal. The lowest foot is on the
## ground, except when `stands` is false: then `down` says how much lower the body is.

const Paws := preload("res://client/look/paws.gd")
const People := preload("res://client/look/people.gd")
const Moves := preload("res://client/look/moves.gd")

const FILE := "res://client/look/animal_moves.json"
const EVERY := 1.0 / 24.0
const BLEND := 0.2
## Up from the ground, or down onto it.
const SLOW_BLEND := 0.5
const PLAYER := "Moves"
const QUIET := "stand"
## The fastest a walk is played: beyond that, legs are a blur.
const FASTEST := 2.0
## How far each foot goes ahead of its leg, and behind it.
const TOES := {
	"chicken": Vector2(0.06, 0.036),
	"chick": Vector2(0.026, 0.016),
	"goose": Vector2(0.117, 0.02),
	"sheep": Vector2(0.084, 0.04),
	"dog": Vector2(0.064, 0.03),
	"cat": Vector2(0.042, 0.02),
	"rat": Vector2(0.02, 0.01),
}

var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE))

var _libraries := {}
var _steps := {}
var _merged := {}
var _unknown := {}


## Everything one kind of animal can do.
func words(kind: String) -> Array[String]:
	var found: Array[String] = []
	found.assign(data[_legs(kind)].keys())
	for word: String in data[kind]:
		if word not in found:
			found.append(word)
	return found


## An animal starts doing something, and goes on until it's told something else. `start` is how
## far in it begins, from 0 to 1.
func play(model: Node3D, kind: String, wanted: String, start := 0.0, still := false) -> void:
	var doing := known(kind, wanted)
	var player := model.get_node_or_null(PLAYER) as AnimationPlayer
	if player == null:
		player = AnimationPlayer.new()
		player.name = PLAYER
		model.set_meta("kind", kind)
		model.add_child(player)
		if not _libraries.has(kind):
			_libraries[kind] = AnimationLibrary.new()
		player.add_animation_library("", _libraries[kind])
		var paws := Paws.new()
		paws.name = Paws.NAME
		paws.toes = TOES[kind]
		People.skeleton(model).add_child(paws)
	var before := player.current_animation
	if before == doing:
		return
	animation(model, kind, doing)
	var now := move(kind, doing)
	var level: bool = before == "" or move(kind, before)["stands"] == now["stands"]
	player.speed_scale = 1.0
	var blend := BLEND if level else SLOW_BLEND
	player.play(doing, blend)
	if before != "":
		(People.skeleton(model).get_node(Paws.NAME) as Paws).bridge(blend)
	player.seek(start * player.current_animation_length, true)
	if still:
		player.pause()
	for lids: MeshInstance3D in model.find_children("lids_lod*", "MeshInstance3D", true, false):
		lids.visible = now.get("eyes_shut", false)


## Lets an animal walk or run at a speed in metres a second, so that its feet don't slide.
func pace(model: Node3D, kind: String, doing: String, speed: float) -> void:
	play(model, kind, doing)
	var own := metres(model, kind, doing) * model.scale.y / float(move(kind, doing)["seconds"])
	(model.get_node(PLAYER) as AnimationPlayer).speed_scale = clampf(speed / own, 0.3, FASTEST)


## The movement for a word. If this kind has none, it stands there, and the log says so once.
func known(kind: String, doing: String) -> String:
	if data[kind].has(doing) or data[_legs(kind)].has(doing):
		return doing
	if not _unknown.has(kind + doing):
		_unknown[kind + doing] = true
		push_warning("There's no movement for a %s to '%s'" % [kind, doing])
	return QUIET


## A movement, with what's special about this kind.
func move(kind: String, doing: String) -> Dictionary:
	if not _merged.has(kind + doing):
		var made := {"stands": true, "down": 0.0}
		made.merge(data[_legs(kind)].get(doing, {}), true)
		made.merge(data[kind].get(doing, {}), true)
		_merged[kind + doing] = made
	return _merged[kind + doing]


func animation(model: Node3D, kind: String, doing: String) -> Animation:
	var library: AnimationLibrary = _libraries.get_or_add(kind, AnimationLibrary.new())
	if not library.has_animation(doing):
		library.add_animation(doing, _make(model, kind, doing))
	return library.get_animation(doing)


## How many metres it gets ahead each time the movement repeats.
func metres(model: Node3D, kind: String, doing: String) -> float:
	animation(model, kind, doing)
	return _steps[kind + doing]


## The bones' angles at one moment.
func moment(kind: String, doing: String, when: float) -> Dictionary:
	var one := move(kind, doing)
	var now := {"stands": one["stands"], "down": one["down"]}
	for key: String in one["moments"]:
		now[key] = Moves.between(one["moments"][key], when)
	return now


## Which of the two shared lists a kind uses: "two" legs or "four".
func _legs(kind: String) -> String:
	return "two" if kind in ["chicken", "chick", "goose"] else "four"


func _make(model: Node3D, kind: String, doing: String) -> Animation:
	var bones: Skeleton3D = People.skeleton(model)
	var path := str(model.get_path_to(bones)) + ":"
	var made := Animation.new()
	made.length = move(kind, doing)["seconds"]
	made.loop_mode = Animation.LOOP_LINEAR
	var places := {}
	for bone in bones.get_bone_count():
		made.add_track(Animation.TYPE_ROTATION_3D)
		made.track_set_path(bone, path + bones.get_bone_name(bone))
	for bone in bones.get_bone_count():
		if bones.get_bone_parent(bone) < 0:
			places[bone] = made.add_track(Animation.TYPE_POSITION_3D)
			made.track_set_path(places[bone], path + bones.get_bone_name(bone))
	var count := maxi(ceili(made.length / EVERY), 12)
	var before: Dictionary = {}
	var steps: Array[float] = []
	for i in count + 1:
		var bent := bend(kind, bones, moment(kind, doing, float(i % count) / count))
		var time := made.length * i / count
		for bone in bones.get_bone_count():
			made.rotation_track_insert_key(bone, time, bent["turns"][bone])
		for bone: int in places:
			var rest := bones.get_bone_rest(bone).origin
			made.position_track_insert_key(places[bone], time, rest + bent["place"])
		var back := 0.0
		for foot: int in before:
			back = maxf(back, before[foot].z - bent["feet"][foot].z)
		if not before.is_empty():
			steps.append(back)
		before = bent["feet"]
	# Whichever foot is on the ground goes back about as fast all the time.
	steps.sort()
	_steps[kind + doing] = steps[steps.size() / 2] * count
	return made


## Each bone's own turn, where the whole animal goes, and where the feet are then.
func bend(kind: String, bones: Skeleton3D, wanted: Dictionary) -> Dictionary:
	var turns: Array[Quaternion] = []
	var turned: Array[Basis] = []
	var joints: Array[Vector3] = []
	var feet := {}
	var low := INF
	for bone in bones.get_bone_count():
		var name := bones.get_bone_name(bone)
		var value: Variant = wanted.get(name, 0.0)
		var angles: Array = value if value is Array else [value, 0.0, 0.0]
		var bent := Basis.from_euler(
			Vector3(deg_to_rad(angles[0]), deg_to_rad(angles[1]), deg_to_rad(angles[2]))
		)
		var rest := bones.get_bone_global_rest(bone)
		var own := rest.basis.orthonormalized()
		var parent := bones.get_bone_parent(bone)
		var before := Basis.IDENTITY
		var above := Basis.IDENTITY
		var joint := rest.origin
		if parent >= 0:
			var rests := bones.get_bone_global_rest(parent)
			before = rests.basis.orthonormalized()
			above = turned[parent]
			joint = joints[parent] + above * (rest.origin - rests.origin)
		turned.append(above * bent)
		joints.append(joint)
		turns.append((before.inverse() * bent * own).get_rotation_quaternion())
		if name.begins_with("leg"):
			feet[bone] = joint + turned[bone] * Vector3(0.0, -rest.origin.y, 0.0)
			for z: float in [TOES[kind].x, -TOES[kind].y]:
				low = minf(low, (feet[bone] + turned[bone] * Vector3(0.0, 0.0, z)).y)
	var lift: float = -low if wanted["stands"] else -float(wanted["down"])
	var place := Vector3(0.0, lift + wanted.get("up", 0.0), wanted.get("ahead", 0.0))
	for foot: int in feet:
		feet[foot] += place
	return {"turns": turns, "place": place, "feet": feet}
