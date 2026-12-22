extends Node3D
## Everybody on the island: who they are, where they are between two snapshots, what they turn
## to and who they're with. Each one is a Person, or a capsule while the kit isn't there.

const Looks := preload("res://client/looks.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const Person := preload("res://client/person.gd")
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
## Farther than this in one frame is no walk: they were put there.
const JUMP := 3.0
const TALK := "talk"
const MOURN := "mourn"


## How somebody stands and moves right now.
class Pose:
	extends RefCounted
	var at := Vector2.INF  # where the sim has them
	var aside := Vector2.ZERO  # from there to where they're drawn
	var goal := Vector2.ZERO  # what `aside` is on the way to
	var step := 0.0  # and how fast
	var up := 0.0  # on a floor above the ground
	var facing := 0.0
	var stand: Workplaces.Stand  # at their work, or null
	var speed := 0.0
	var feet := Vector3.ZERO  # where they're drawn
	var company := ""  # who they're with, or ""
	var looks_again_in := 0.0  # seconds until they look for company
	var is_still_for := STOPS_AFTER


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
			bodies[id] = _capsule(family) if kit == null else Person.new(id, who, kit)
			_add_label(bodies[id], villager.name)
			add_child(bodies[id])
		if id not in _poses:
			_poses[id] = Pose.new()
		bodies[id].visible = not villager.is_inside
	for id: String in _poses.keys():
		if id not in bodies:
			_poses.erase(id)
			_workplaces.leave(id)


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
	var at := _model.position_of(id)
	var walks := _model.speed_of(id)
	var goal := Vector2.ZERO
	var goal_up := 0.0
	# Only the last steps lead to their work: until then they go where the sim says.
	if pose.stand != null and walks == 0.0:
		goal = pose.stand.at - villager.to
		goal_up = pose.stand.up
	var before := pose.at + pose.aside
	var is_put_there := not pose.at.is_finite() or walks == 0.0 and pose.at.distance_to(at) > JUMP
	if is_put_there:
		pose.aside = goal
		pose.up = goal_up
		before = at + goal
	if pose.goal != goal:
		pose.goal = goal
		pose.step = maxf(pose.aside.distance_to(goal) / STEP_SECONDS, SLOWEST_STEP)
	pose.aside = pose.aside.move_toward(goal, pose.step * delta)
	pose.up = move_toward(pose.up, goal_up, pose.step * delta)
	pose.at = at
	var moved := at + pose.aside - before
	if moved.length() > 0.0005 and delta > 0.0:
		pose.speed = moved.length() / delta
		pose.is_still_for = 0.0
		pose.facing = _turned(pose.facing, atan2(moved.x, moved.y), delta)
	else:
		pose.is_still_for += delta
		if pose.is_still_for >= STOPS_AFTER:
			pose.speed = 0.0
	villager.aside = Vector3(pose.aside.x, pose.up, pose.aside.y)
	pose.feet = _model.drawn_at(id)


func _act(id: String, delta: float, camera: Camera3D) -> void:
	var body := bodies[id]
	var pose := _poses[id]
	var villager := _model.villagers[id]
	var feet := pose.feet
	var label: Label3D = body.get_child(0)
	label.modulate = Color.YELLOW if id == _model.selected else Color.WHITE
	var person := body as Person
	if person == null:
		body.position = feet + Vector3.UP * ViewModel.HEIGHT / 2.0
		return
	body.position = feet
	if not body.visible:
		return
	if pose.speed == 0.0:
		_look_at_company(id, person, delta)
	body.rotation.y = pose.facing
	# A floor is flat, and so is the ground without a function.
	person.stand_on(Callable() if pose.up > 0.0 else _model.hills.height_at)
	person.gesture(villager.gesture)
	person.act(villager.doing, villager.carrying, pose.speed)
	person.advance(delta, _distance(camera, feet))


## People turn to their work, or to whoever they're with. A gesture for two ends when the other
## one goes.
func _look_at_company(id: String, person: Person, delta: float) -> void:
	var pose := _poses[id]
	var villager := _model.villagers[id]
	var is_pair := person.needs_partner()
	if is_pair or villager.doing == TALK:
		var reach := PAIR_REACH if is_pair else TALK_REACH
		pose.looks_again_in -= delta
		if not _is_company(pose, pose.company, reach):
			pose.company = ""
			if is_pair or pose.looks_again_in <= 0.0:
				pose.looks_again_in = LOOKS_EVERY
				pose.company = _closest_company(id, reach)
		if pose.company.is_empty():
			person.stop_gesture()
		else:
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
	var label := Label3D.new()
	label.text = text
	label.font_size = 64
	label.outline_size = 16
	label.pixel_size = 0.012
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = (Person.HEIGHT if body is Person else ViewModel.HEIGHT / 2.0) + 0.5
	body.add_child(label)
	body.move_child(label, 0)


func _remove(ids: Array) -> void:
	for id: String in ids:
		if id in bodies:
			bodies[id].queue_free()
			bodies.erase(id)
