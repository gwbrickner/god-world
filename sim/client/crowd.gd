extends Node3D
## Everybody on the island: who they are, where they are between two snapshots, what they turn
## to and who they're with. Each one is a Person, or a capsule while the kit isn't there.

const Looks := preload("res://client/looks.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const Names := preload("res://client/names.gd")
const Person := preload("res://client/person.gd")
const Trail := preload("res://client/trail.gd")
const ViewModel := preload("res://client/view_model.gd")
const Workplaces := preload("res://client/workplaces.gd")

const FAMILY_COLORS: Array[Color] = [
	Color("d1495b"), Color("edae49"), Color("30638e"), Color("7b4b94"), Color("2f9c95")
]
const BODY_RADIUS := 0.35

## How long somebody takes for the steps from where the sim has them to their work, and the
## slowest they go.
const STEP_SECONDS := 1.2
const SLOWEST_STEP := 0.5
## The next snapshot may be a little late, and nobody stops for that.
const STOPS_AFTER := 0.15
const TURNS_PER_SECOND := 9.0
## How often somebody who talks to nobody looks for company, in seconds.
const LOOKS_EVERY := 0.25
## How close people are who talk with each other, or do something for two.
const TALK_REACH := 4.0
const PAIR_REACH := 2.5
## Which way people go when the sim's are faster than legs: a letter of walking.json. An
## argument like `--walking=B` after `--` picks another one for this run.
const WALKING := "res://client/look/walking.json"
const WALKING_ARG := "--walking="
const RUN := "B"
const SLIDE := "C"
const CHILDREN: Array[String] = ["small_child", "child"]
const GETS_WET: Array[String] = ["rain", "storm"]
const TALK := "talk"
const MOURN := "mourn"
const PROPOSE := "propose"


## Two people who do a gesture together: first they go to their places, and then they do it.
class Pair:
	extends RefCounted
	var word := ""
	var places := {}  # villager id -> [where, which way they look, in degrees]
	var has_begun := false
	var seconds := 0.0  # until it's over


## How somebody stands and moves right now.
class Pose:
	extends RefCounted
	var trail := Trail.new()
	var was_put := true  # at once, instead of walking there
	var aside := Vector2.ZERO  # from the trail to where they're drawn, at their work
	var carried := ""  # as in the last snapshot
	var goal := Vector2.ZERO  # what `aside` is on the way to
	var step := 0.0  # and how fast
	var up := 0.0  # on a floor above the ground
	var facing := 0.0
	var stand: Workplaces.Stand  # at their work, or null
	var speed := 0.0
	var feet := Vector3.ZERO  # where they're drawn
	var company := ""  # who they're with, or ""
	var looks_again_in := 0.0  # seconds until they look for company
	var pair: Pair  # what they do together with somebody, or null
	var tried := ""  # the gesture for two that's been dealt with
	var is_still_for := STOPS_AFTER


var way: String = JSON.parse_string(FileAccess.get_file_as_string(WALKING))["way"]

## What's drawn, by villager id. The first child is always the label.
var bodies: Dictionary[String, Node3D] = {}

var _model: ViewModel
var _library: ModelLibrary
var _workplaces := Workplaces.new()
var _poses: Dictionary[String, Pose] = {}
var _drawn_snapshot := 0
var _drawn_static := 0


func _init(model: ViewModel, library: ModelLibrary) -> void:
	_model = model
	_library = library
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(WALKING_ARG):
			way = argument.trim_prefix(WALKING_ARG).to_upper()


func use_models(library: ModelLibrary) -> void:
	_library = library
	_remove(bodies.keys())
	_drawn_snapshot = 0


## Once a frame. `shapes` is what's drawn for each place and project.
func draw(delta: float, camera: Camera3D, shapes: Dictionary, graves: Array) -> void:
	if _drawn_snapshot != _model.snapshot_version or _drawn_static != _model.static_version:
		_drawn_snapshot = _model.snapshot_version
		_drawn_static = _model.static_version
		_meet_everyone()
		_send_to_work(shapes, graves)
	for id in bodies:
		_move(id, delta)
	for id in bodies:
		_find_a_pair(id)
	for id in bodies:
		_act(id, delta, camera)


func _meet_everyone() -> void:
	_remove(bodies.keys().filter(func(id: String) -> bool: return id not in _model.villagers))
	var families := _families()
	var kit := _library.people()
	for id in _model.villagers:
		var villager := _model.villagers[id]
		var family := families.find(villager.family)
		var who := {} if kit == null else Looks.of(id, _model, family, kit.data["colours"])
		var known := bodies.get(id) as Node3D
		var is_same: bool = (
			known != null
			and (known as Person == null or (known as Person).who == who)
			and (known.get_child(0) as Label3D).text == villager.name
		)
		if not is_same:
			_remove([id])
			bodies[id] = (
				_capsule(family) if kit == null else Person.new(id, who, kit, _library.wardrobe())
			)
			_add_label(bodies[id], villager.name)
			add_child(bodies[id])
		if id not in _poses:
			_poses[id] = Pose.new()
		_go_on(_poses[id], villager)
	for id: String in _poses.keys():
		if id not in bodies:
			_poses.erase(id)
			_workplaces.leave(id)


## A new snapshot says where they are by now.
func _go_on(pose: Pose, villager: ViewModel.Villager) -> void:
	if not pose.trail.at.is_finite() or villager.is_put:
		pose.trail.put(villager.to)
		pose.was_put = true
	else:
		pose.trail.add(villager.to, _model.tick, pose.carried)
	pose.carried = villager.carrying


## Whoever works at something steps up to it. That's known before they get there, so they walk
## right to it.
func _send_to_work(shapes: Dictionary, graves: Array) -> void:
	var places := {}
	for place: Dictionary in _model.places + _model.projects:
		places[place["id"]] = place
	for id in _model.villagers:
		var villager := _model.villagers[id]
		var person := bodies[id] as Person
		var pose := _poses[id]
		pose.stand = null
		var away := -1.0 if person == null else person.away(villager.doing)
		if away < 0.0 or villager.is_inside:
			_workplaces.leave(id)
		elif villager.doing == MOURN:
			_workplaces.leave(id)
			pose.stand = _at_a_grave(villager.to, graves, away)
		elif villager.place in places and villager.place in shapes:
			var place: Dictionary = places[villager.place]
			pose.stand = _workplaces.stand_at(id, villager.to, place, shapes[villager.place], away)


func _at_a_grave(from: Vector2, graves: Array, away: float) -> Workplaces.Stand:
	var closest := Vector2.INF
	for grave: Dictionary in graves:
		var at := Vector2(grave["x"], grave["z"])
		if from.distance_to(at) < minf(from.distance_to(closest), Workplaces.GRAVE_NEAR):
			closest = at
	return Workplaces.beside(from, closest, away) if closest.is_finite() else null


func _move(id: String, delta: float) -> void:
	var pose := _poses[id]
	var villager := _model.villagers[id]
	var before := pose.trail.at + pose.aside
	pose.trail.go(
		delta, _top_speed(id), _model.seconds_left(), _model.tick, _model.seconds_per_tick()
	)
	var goal := Vector2.ZERO
	var goal_up := 0.0
	# Only the last steps lead to their work: until then they go where the sim says.
	if pose.pair != null and pose.trail.is_there():
		var place: Vector3 = pose.pair.places[id][0]
		goal = Vector2(place.x, place.z) - villager.to
	elif pose.stand != null and pose.trail.is_there():
		goal = pose.stand.at - villager.to
		var level := pose.stand.level
		if not is_nan(level):
			goal_up = level - _model.hills.height_at(pose.stand.at.x, pose.stand.at.y)
	if pose.was_put:
		pose.was_put = false
		pose.aside = goal
		pose.up = goal_up
		before = pose.trail.at + goal
	if pose.goal != goal:
		pose.goal = goal
		pose.step = maxf(pose.aside.distance_to(goal) / STEP_SECONDS, SLOWEST_STEP)
	pose.aside = pose.aside.move_toward(goal, pose.step * delta)
	pose.up = move_toward(pose.up, goal_up, pose.step * delta)
	var moved := pose.trail.at + pose.aside - before
	if moved.length() > 0.0005 and delta > 0.0:
		pose.speed = moved.length() / delta
		pose.is_still_for = 0.0
		pose.facing = _turned(pose.facing, atan2(moved.x, moved.y), delta)
	else:
		pose.is_still_for += delta
		if pose.is_still_for >= STOPS_AFTER:
			pose.speed = 0.0
	villager.behind = pose.trail.at - _model.position_of(id)
	villager.aside = Vector3(pose.aside.x, pose.up, pose.aside.y)
	# Whoever goes inside is seen until they get there.
	villager.is_drawn = not villager.is_inside or not pose.trail.is_there()
	bodies[id].visible = villager.is_drawn
	pose.feet = _model.drawn_at(id)
	var is_person := bodies[id] is Person
	bodies[id].position = pose.feet + Vector3.UP * (0.0 if is_person else ViewModel.HEIGHT / 2.0)


## How fast somebody may go before they fall behind the sim, in metres a second.
func _top_speed(id: String) -> float:
	var person := bodies[id] as Person
	if person == null or way == SLIDE or _model.speed["mode"] == "fast":
		return INF
	var pose := _poses[id]
	var villager := _model.villagers[id]
	var is_in_a_hurry: bool = (
		villager.doing == Person.RUN
		or person.who["size"] in CHILDREN
		or _model.weather.get("kind", "") in GETS_WET
	)
	return person.set_gait(villager.doing, pose.trail.carrying(), way == RUN and is_in_a_hurry)


func _act(id: String, delta: float, camera: Camera3D) -> void:
	var body := bodies[id]
	var pose := _poses[id]
	var villager := _model.villagers[id]
	var feet := pose.feet
	var label: Label3D = body.get_child(0)
	var color := Color.YELLOW if id == _model.selected else Color.WHITE
	if label.modulate != color:  # setting it draws the text again
		label.modulate = color
	var person := body as Person
	if person == null or not body.visible:
		return
	if pose.speed == 0.0:
		_look_at_company(id, delta)
	body.rotation.y = pose.facing
	# A floor is flat, and so is the ground without a function.
	person.stand_on(Callable() if pose.up > 0.0 else _model.hills.height_at)
	# Nobody hugs the air.
	if pose.pair == null and not person.takes_two(villager.gesture):
		person.gesture(villager.gesture)
	_do_together(id, person, delta)
	var is_there := pose.trail.is_there()
	person.act(villager.doing, villager.carrying if is_there else pose.trail.carrying(), pose.speed)
	person.advance(delta, _distance(camera, feet))


## A new gesture for two needs somebody who stands close by. Both go to their places for it.
func _find_a_pair(id: String) -> void:
	var pose := _poses[id]
	var word := _model.villagers[id].gesture
	if word == pose.tried:
		return
	var person := bodies[id] as Person
	pose.tried = ""
	if person == null or word.is_empty() or pose.speed > 0.0 or pose.pair != null:
		return
	var other := _closest_company(id, PAIR_REACH)
	if other.is_empty() or _poses[other].pair != null or not bodies[id].visible:
		return
	var partner := bodies[other] as Person
	if not person.is_for_two(word, partner):
		return
	var pair := Pair.new()
	pair.word = word
	pair.seconds = person.seconds_of(word)
	var places := person.places_for(word, partner)
	pair.places = {id: places[0], other: places[1]}
	for one: String in pair.places:
		_poses[one].pair = pair
		_poses[one].tried = word


## Once both are at their places it begins. It's over when its time is up, or when one of them
## goes: then the kit lets the other one go too.
func _do_together(id: String, person: Person, delta: float) -> void:
	var pair := _poses[id].pair
	if pair == null:
		return
	var ids := pair.places.keys()
	var is_first: bool = ids[0] == id
	var are_both_here := ids.all(
		func(one: String) -> bool:
			return one in bodies and bodies[one].visible and _poses[one].trail.is_there()
	)
	if not are_both_here or pair.seconds <= 0.0:
		if not are_both_here:
			person.stop_gesture()
		_poses[id].pair = null
		return
	if pair.has_begun:
		pair.seconds -= delta if is_first else 0.0
	elif is_first and ids.all(func(one: String) -> bool: return _is_in_place(one)):
		pair.has_begun = true
		var partner := bodies[ids[1]] as Person
		person.gesture(pair.word, partner)
		# Whoever is asked only listens.
		if pair.word != PROPOSE:
			partner.gesture(pair.word, person)


func _is_in_place(id: String) -> bool:
	var place: Array = _poses[id].pair.places[id]
	var way: Vector3 = place[0] - _poses[id].feet
	var is_turned := absf(angle_difference(_poses[id].facing, deg_to_rad(place[1]))) < 0.15
	return Vector2(way.x, way.z).length() < 0.03 and is_turned


## People turn to their work, or to whoever they're with.
func _look_at_company(id: String, delta: float) -> void:
	var pose := _poses[id]
	var villager := _model.villagers[id]
	if pose.pair != null:
		pose.facing = _turned(pose.facing, deg_to_rad(pose.pair.places[id][1]), delta)
	elif villager.doing == TALK:
		pose.looks_again_in -= delta
		if not _is_company(pose, pose.company, TALK_REACH):
			pose.company = ""
			if pose.looks_again_in <= 0.0:
				pose.looks_again_in = LOOKS_EVERY
				pose.company = _closest_company(id, TALK_REACH)
		if not pose.company.is_empty():
			var way := _poses[pose.company].feet - pose.feet
			pose.facing = _turned(pose.facing, atan2(way.x, way.z), delta)
	elif pose.stand != null:
		pose.facing = _turned(pose.facing, pose.stand.facing, delta)


## Whether somebody is close, stands still too, and is outside.
func _is_company(pose: Pose, other: String, reach: float) -> bool:
	return (
		other in bodies
		and _poses[other].speed == 0.0
		and bodies[other].visible
		and pose.feet.distance_to(_poses[other].feet) <= reach
	)


## The closest one. Somebody who talks as well comes first.
func _closest_company(id: String, reach: float) -> String:
	var found := ""
	var best := INF
	for other in bodies:
		if other == id or not _is_company(_poses[id], other, reach):
			continue
		var distance := _poses[id].feet.distance_to(_poses[other].feet)
		if _model.villagers[other].doing != TALK and _model.villagers[other].gesture.is_empty():
			distance += reach
		if distance < best:
			best = distance
			found = other
	return found


func _turned(from: float, to: float, delta: float) -> float:
	return lerp_angle(from, to, 1.0 - exp(-TURNS_PER_SECOND * delta))


## INF for somebody the camera can't see.
static func _distance(camera: Camera3D, feet: Vector3) -> float:
	var middle := feet + Vector3.UP * 0.5
	var distance := camera.global_position.distance_to(middle)
	return distance if distance < 4.0 or camera.is_position_in_frustum(middle) else INF


## As on the panel: by the name of the family.
func _families() -> Array:
	var families := {}
	for id in _model.villagers:
		families[_model.villagers[id].family] = true
	var names := families.keys()
	names.sort()
	return names


func _capsule(family: int) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = BODY_RADIUS
	mesh.height = ViewModel.HEIGHT
	var material := StandardMaterial3D.new()
	material.albedo_color = FAMILY_COLORS[family % FAMILY_COLORS.size()]
	material.roughness = 1.0
	var body := MeshInstance3D.new()
	body.mesh = mesh
	body.material_override = material
	return body


func _add_label(body: Node3D, text: String) -> void:
	var label := Names.label(text)
	label.position.y = (Person.HEIGHT if body is Person else ViewModel.HEIGHT / 2.0) + 0.3
	Names.fade(label)
	body.add_child(label)
	body.move_child(label, 0)


func _remove(ids: Array) -> void:
	for id: String in ids:
		if id in bodies:
			bodies[id].queue_free()
			bodies.erase(id)
