extends Node3D
## Everybody on the island: who they are, where they are between two snapshots, what they turn
## to and who they're with. Each one is a Person, or a capsule while the kit isn't there.

const Blankets := preload("res://client/blankets.gd")
const Company := preload("res://client/company.gd")
const Looks := preload("res://client/looks.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const Names := preload("res://client/names.gd")
const Person := preload("res://client/person.gd")
const Trail := preload("res://client/trail.gd")
const Rhythm := preload("res://client/rhythm.gd")
const ViewModel := preload("res://client/view_model.gd")
const Solids := preload("res://client/solids.gd")
const WayIn := preload("res://client/way_in.gd")
const Wilds := preload("res://client/wilds.gd")
const Workplaces := preload("res://client/workplaces.gd")

const FAMILY_COLORS: Array[Color] = [
	Color("d1495b"), Color("edae49"), Color("30638e"), Color("7b4b94"), Color("2f9c95")
]
const BODY_RADIUS := 0.35

## Steps of their own that are longer than this are taken briskly, in metres.
const FAR_STEPS := 5.0
const SLOWEST_STEP := 0.5
## Without the kit, in metres a second. And how fast they get up on a floor.
const OWN_PACE := 0.8
const STEP_UP := 0.6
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
const SIZES := {"small_child": 0.6, "child": 0.78}
const NAME := "name"
const TALK := "talk"
const SLEEP := "sleep"
const SIT := "sit"
const BUILD := "build"
const ALONG := 0.2  # in metres, more than anything goes in a frame
const CLAY := "clay"
const BY_HAND := "tend"  # without a tool, for what a hammer would break
const FENCE := "fence"  # what they build of a field with a hammer
const LOOK_UP := "look_up"
## After lightning: how long they look, and how long one takes at most to notice, in seconds.
const LOOKS_AT_IT := 5.0
const QUICKLY := 0.2
const LOOK_UP_LONG := "look_up_long"  # the same, for as long as there's something to see
const MOURN := "mourn"
## So many minutes before a wedding the couple and the guests set off.
const SETS_OFF := 15
const BIG_DAYS: Array[String] = ["watch_boats", "celebrate"]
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
	var steps: Array[Vector2] = []  # their own, that the sim knows nothing of
	var gate: WayIn  # of the last fence they were behind, or null
	var was_there := true
	var strayed_from := Vector2.INF  # where the sim's way goes on after steps of their own
	var carried := ""  # as in the last snapshot
	var goal := Vector2.INF  # where the steps lead
	var up := 0.0  # on a floor above the ground
	var facing := 0.0
	var stand: Workplaces.Stand  # at their work, or null
	var speed := 0.0
	var feet := Vector3.ZERO  # where they're drawn
	var company := ""  # who they're with, or ""
	var looks_again_in := 0.0  # seconds until they look for company
	var pair: Pair  # what they do together with somebody, or null
	var beside := []  # where they stand with somebody, and which way they look, or []
	var reaction := ""  # to something he did near, in so many seconds
	var reacts_in := 0.0
	var looks_at := Vector2.ZERO  # something that happens there, for so many seconds
	var looks_for := 0.0
	var tried := ""  # the gesture for two that's been dealt with
	var is_still_for := STOPS_AFTER
	var held_up_for := 0.0  # by something solid, in seconds


var way: String = JSON.parse_string(FileAccess.get_file_as_string(WALKING))["way"]
var solids := Solids.new()
## Deposit -> the building on it, by place id.
var built_over := {}
var sea_is_down := 0.0  # at low tide, in metres

## What's drawn, by villager id. The first child is always the label.
var bodies: Dictionary[String, Node3D] = {}

var _model: ViewModel
var _library: ModelLibrary
var _workplaces := Workplaces.new()
## Their places on a big day, by villager id: at the shore, on a bench, under the arch.
var _big_day: Dictionary[String, Workplaces.Stand] = {}
var _rhythm := Rhythm.new()
var _on_bench: Dictionary[String, Workplaces.Stand] = {}
var _at_a_mill: Dictionary[String, Workplaces.Stand] = {}
var _movers := {}  # who says it -> villager id -> Workplaces.Stand
var _last_seat: Dictionary[String, Workplaces.Stand] = {}
var _blankets := Blankets.new()
var _in_wreck := {}  # villager id -> where they are in it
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
		_stand_together()
	for id in bodies:
		_move(id, delta)
	for id in bodies:
		_find_a_pair(id)
	for id in bodies:
		_act(id, delta, camera)


## Who sits down on the bench by the well or around a campfire, and where: villager id ->
## Workplaces.Stand.
func sit_down(places: Dictionary) -> void:
	_on_bench.assign(places)
	_drawn_snapshot = 0


## Where somebody sits down for the last time: villager id -> Workplaces.Stand.
func seat_last(places: Dictionary) -> void:
	if places.keys() != _last_seat.keys():
		_drawn_snapshot = 0
	_last_seat.assign(places)


## Gives away somebody who's gone from the snapshot, as they are, or null if they aren't drawn.
func release(id: String) -> Person:
	var person := bodies.get(id) as Person
	if person == null or not person.visible:
		return null
	bodies.erase(id)
	_poses.erase(id)
	_workplaces.leave(id)
	return person


## He has struck there with his lightning. Whoever is near turns to it. Most flinch, and whoever
## fears him ducks.
func flinch_at(spot: Vector3, near: float) -> void:
	for id in bodies:
		var pose := _poses[id]
		var villager := _model.villagers[id]
		if villager.doing == SLEEP or pose.feet.distance_to(spot) > near:
			continue
		pose.looks_at = Vector2(spot.x, spot.z)
		pose.looks_for = LOOKS_AT_IT
		pose.reaction = "duck" if villager.feels == "fear" else "flinch"
		pose.reacts_in = randf() * QUICKLY


## Whoever stands so near turns there and looks up for so many seconds.
func look_up_at(spot: Vector3, near: float, seconds: float) -> void:
	var gestures := _library.people().gestures
	gestures.data[LOOK_UP_LONG] = Company.lasting(gestures.data[LOOK_UP], seconds)
	for id in bodies:
		var pose := _poses[id]
		var is_awake := _model.villagers[id].doing != SLEEP
		if is_awake and pose.speed == 0.0 and pose.feet.distance_to(spot) < near:
			pose.looks_at = Vector2(spot.x, spot.z)
			pose.looks_for = seconds
			pose.reaction = LOOK_UP_LONG
			pose.reacts_in = randf() * Company.NOTICES_AFTER


## Where people have their places on a big day: villager id -> Workplaces.Stand. They count while
## those people do what the day is for.
func gather_at(places: Dictionary) -> void:
	_big_day.assign(places)
	_drawn_snapshot = 0  # they go there at once


## Where everybody is who can be seen, by villager id.
func seen_at() -> Dictionary:
	var found := {}
	for id in bodies:
		if bodies[id].visible:
			found[id] = _poses[id].feet
	return found


## Whether somebody who the sim has at a place already is still walking there.
func awaits(place: String) -> bool:
	return _poses.keys().any(
		func(id: String) -> bool:
			var is_at_it: bool = id in _model.villagers and _model.villagers[id].place == place
			return is_at_it and not _poses[id].trail.is_there()
	)


## How big everybody is next to an adult, for the prints of their feet.
func sizes() -> Dictionary:
	var found := {}
	for id in bodies:
		var person := bodies[id] as Person
		found[id] = SIZES.get(person.who["size"], 1.0) if person != null else 1.0
	return found


func _meet_everyone() -> void:
	_remove(bodies.keys().filter(func(id: String) -> bool: return id not in _model.villagers))
	var kit := _library.people()
	for id in _model.villagers:
		var villager := _model.villagers[id]
		var family := Looks.number_of(villager.family, _model)
		var who := {} if kit == null else Looks.of(id, _model, family, kit.data["colours"])
		var known := bodies.get(id) as Node3D
		var is_same: bool = (
			known != null
			and (known as Person == null or (known as Person).who == who)
			and known.get_meta(NAME) == villager.name
		)
		if not is_same:
			_remove([id])
			bodies[id] = (
				_capsule(family) if kit == null else Person.new(id, who, kit, _library.wardrobe())
			)
			bodies[id].set_meta(NAME, villager.name)  # the label writes it with a big letter
			_add_label(bodies[id], villager.name)
			add_child(bodies[id])
		var person := bodies[id] as Person
		if person != null:
			var cloak := villager.cloak.map(Looks.colour_of.bind(_model))
			var marries: bool = id in _model.wedding.get("villager_ids", [])
			person.dress(_model.date()["season"], _model.weather.get("kind", ""), marries, cloak)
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
	# Whoever digs at a deposit with a building on it works at the building.
	shapes = shapes if built_over.is_empty() else shapes.duplicate()
	for deposit: String in built_over:
		if built_over[deposit] in places and built_over[deposit] in shapes:
			places[deposit] = places[built_over[deposit]]
			shapes[deposit] = shapes[built_over[deposit]]
	_in_wreck = _blankets.places(_model, shapes)
	for id in _model.villagers:
		var villager := _model.villagers[id]
		var person := bodies[id] as Person
		var pose := _poses[id]
		pose.stand = null
		var away := -1.0 if person == null else person.away(villager.doing)
		if id in _in_wreck:
			_workplaces.leave(id)
			pose.stand = _in_wreck[id]
		elif person != null and villager.doing in BIG_DAYS and id in _big_day:
			_workplaces.leave(id)
			pose.stand = _big_day[id]
		elif person != null and id in _last_seat and villager.doing == SIT:
			_workplaces.leave(id)
			pose.stand = _last_seat[id]
		elif person != null and id in _at_a_mill:
			_workplaces.leave(id)
			pose.stand = _at_a_mill[id]
		elif person != null and id in _on_bench:
			_workplaces.leave(id)
			pose.stand = _on_bench[id]
		elif away < 0.0 or villager.is_inside:
			_workplaces.leave(id)
		elif villager.doing == MOURN:
			_workplaces.leave(id)
			pose.stand = _at_a_grave(villager.to, graves, away)
		elif villager.place in places and villager.place in shapes:
			var place: Dictionary = places[villager.place]
			var shape: Node3D = shapes[villager.place]
			var beach: Workplaces.Stand = null
			if villager.place == Workplaces.BEACH and sea_is_down > 0.0:
				var ground := _model.hills.height_at
				var now := 0 if _model.is_fast() else _model.tick
				beach = _workplaces.on_wet_sand(id, shape, ground, sea_is_down, now)
			if beach != null:
				pose.stand = beach
			elif Workplaces.is_field(shape):
				var tick := 0 if _model.is_fast() else _model.tick
				pose.stand = _workplaces.in_a_field(id, villager.to, place, shape, tick)
				if villager.doing == BUILD and place.get("stage_label", "") != FENCE:
					pose.stand.doing = Person.HOE
			else:
				pose.stand = _workplaces.stand_at(id, villager.to, place, shape, away)
				if villager.doing == BUILD and is_made_of_clay(place):
					pose.stand.doing = BY_HAND
		else:
			_workplaces.leave(id)
			var thing := _model.wilds.at_work(id, villager.to, villager.doing, villager.place)
			if thing != null and thing.kind == Wilds.SHOAL:
				var ground := _model.hills.height_at
				pose.stand = Workplaces.before_a_shoal(villager.to, thing.at, ground, sea_is_down)
			elif thing != null:
				away += Wilds.thickness(thing)
				pose.stand = Workplaces.beside(villager.to, thing.at, away)
				if thing.kind == Wilds.SHELLS:
					pose.stand.doing = Workplaces.COMBS


## Mostly, like a row of jars. An older sim sends no `cost`.
static func is_made_of_clay(project: Dictionary) -> bool:
	var cost: Dictionary = project.get("cost", {})
	var others := 0.0
	for item: String in cost:
		others += cost[item] if item != CLAY else 0
	return cost.get(CLAY, 0) > others


## Friends step closer, and rivals apart. In fast time nobody has the time.
func _stand_together() -> void:
	var at_work := {}
	for id in _poses:
		_poses[id].beside = []
		if _poses[id].stand != null:
			at_work[id] = _poses[id].stand.at
	if _model.is_fast():
		return
	var places := Company.places(_model, bodies, at_work)
	for id: String in places:
		# Two on both sides of the well would meet in it. They stay where they are, and talk over it.
		var other: String = _model.villagers[id].beside.get("id", "")
		if solids.holds(places[id][0]) or other in places and solids.holds(places[other][0]):
			continue
		_poses[id].beside = places[id]


## He did something there. Whoever trusts him a lot looks up and smiles, and whoever fears him
## ducks, one a little after the other.
func react_to(spot: Vector3) -> void:
	for id in bodies:
		var pose := _poses[id]
		var word: String = Company.REACTIONS.get(_model.villagers[id].feels, "")
		if not word.is_empty() and pose.feet.distance_to(spot) < Company.NOTICES:
			pose.reaction = word
			pose.reacts_in = randf() * Company.NOTICES_AFTER


## Whoever mourns alone steps close. At a funeral the sim gives everybody a place of their own
## around the grave, and they only turn to it.
func _at_a_grave(from: Vector2, graves: Array, away: float) -> Workplaces.Stand:
	var closest := Vector2.INF
	if not _model.funeral.is_empty():
		away = INF
		graves = graves.filter(
			func(grave: Dictionary) -> bool: return grave["id"] == _model.funeral["villager_id"]
		)
	for grave: Dictionary in graves:
		var at := Vector2(grave["x"], grave["z"])
		if from.distance_to(at) < minf(from.distance_to(closest), Workplaces.GRAVE_NEAR):
			closest = at
	return Workplaces.beside(from, closest, away) if closest.is_finite() else null


func _move(id: String, delta: float) -> void:
	var pose := _poses[id]
	var villager := _model.villagers[id]
	var trail := pose.trail
	if pose.stand != null and pose.stand.gate != null and pose.stand.gate.takes_over(trail.at):
		trail.leave()
	var goal := _goal_of(id)
	_go_along(pose, goal)
	if pose.was_put:
		pose.was_put = false
		trail.at = goal
		pose.steps.clear()
		pose.gate = pose.stand.gate if goal != trail.last and pose.stand != null else null
	var before := trail.at
	var toward := trail.next()
	var top := _top_speed(id)
	if pose.goal != goal or pose.was_there != trail.is_there():
		pose.goal = goal
		pose.was_there = trail.is_there()
		_plan_steps(pose, goal)
	if not pose.steps.is_empty():
		toward = pose.steps[0]
	if pose.steps.is_empty():
		trail.go(delta, top, _model.seconds_left(), _model.tick, _model.seconds_per_tick())
	else:
		_take_steps(pose, _step_speed(id, top, pose) * delta)
	# Whatever brought them there: the sim's way, their own steps, or a stop of fast speed.
	var there := solids.step(before, trail.at, toward)
	pose.held_up_for = pose.held_up_for + delta if there != trail.at else 0.0
	if pose.held_up_for < Solids.GIVES_UP:
		trail.at = there
	var level := NAN
	if pose.steps.is_empty() and pose.stand != null and trail.at == pose.stand.at:
		level = pose.stand.level
	var goal_up := 0.0 if is_nan(level) else level - _model.hills.height_at(goal.x, goal.y)
	pose.up = move_toward(pose.up, goal_up, STEP_UP * delta)
	var moved := trail.at - before
	if moved.length() > 0.0005 and delta > 0.0:
		pose.speed = moved.length() / delta
		pose.is_still_for = 0.0
		pose.facing = _turned(pose.facing, atan2(moved.x, moved.y), delta)
	else:
		pose.is_still_for += delta
		if pose.is_still_for >= STOPS_AFTER:
			pose.speed = 0.0
	var off := trail.at - _model.position_of(id)
	villager.aside = Vector3(off.x, pose.up, off.y)
	# On steps of their own, or at the end of them, or on the way back to the sim's.
	villager.strays = not pose.steps.is_empty() or trail.is_there() and trail.at != trail.last
	if villager.strays:
		pose.strayed_from = trail.next()
	elif trail.next() == pose.strayed_from and trail.at != trail.next():
		villager.strays = true
	# Whoever goes inside is seen until they get there.
	villager.is_drawn = not villager.is_inside or not trail.is_there() or id in _in_wreck
	bodies[id].visible = villager.is_drawn
	pose.feet = _model.drawn_at(id)
	var is_person := bodies[id] is Person
	bodies[id].position = pose.feet + Vector3.UP * (0.0 if is_person else ViewModel.HEIGHT / 2.0)


## Somebody at a stand that moves is taken along. Their own movement has the steps for it.
static func _go_along(pose: Pose, goal: Vector2) -> void:
	if pose.stand == null or not pose.stand.goes_along or not pose.trail.is_there():
		return
	if pose.trail.at.distance_to(goal) < ALONG:
		pose.trail.at = goal
		pose.goal = goal
		pose.steps.clear()
		pose.facing = pose.stand.facing


## Whether somebody has reached where they stand to work.
func is_at_their_stand(id: String) -> bool:
	var pose: Pose = _poses.get(id)
	return pose != null and pose.stand != null and pose.trail.at == pose.stand.at


## How fast somebody gets ahead with a movement at its own speed, in metres a second.
func pace_of(id: String, word: String) -> float:
	var person := bodies.get(id) as Person
	if person == null:
		return 0.0
	var moves := _library.people().moves
	return moves.metres(person.model, word, person.who["size"]) / moves.data[word]["seconds"]


## Who pushes a mill, and where: villager id -> Workplaces.Stand. The places move by themselves.
## `what` is who says it: the hand mill, or what stands on the deposits.
func push_mills(places: Dictionary, what := "mills") -> void:
	_movers[what] = places
	_at_a_mill.clear()
	for those: Dictionary in _movers.values():
		_at_a_mill.merge(those)
	_drawn_snapshot = 0


## Where they want to be in the end: with somebody, at their work, or where the sim has them.
## While the sim has them on the way it's only that.
func _goal_of(id: String) -> Vector2:
	var pose := _poses[id]
	if pose.trail.is_there() and pose.pair != null:
		var place: Vector3 = pose.pair.places[id][0]
		return Vector2(place.x, place.z)
	if pose.trail.is_there() and pose.stand != null:
		return pose.stand.at
	if pose.trail.is_there() and not pose.beside.is_empty():
		return pose.beside[0]
	return pose.trail.last


## The steps to a new goal: out by the gate of the fence they're behind, around it, and in by
## the next one. Without a fence it's straight there. While the sim is on the way somewhere, they
## only lead back to its way.
func _plan_steps(pose: Pose, goal: Vector2) -> void:
	pose.steps.clear()
	var trail := pose.trail
	var is_there := trail.is_there()
	var next: WayIn = null
	if is_there and pose.pair == null and pose.stand != null:
		next = pose.stand.gate
	var then := next.outside if next != null else goal if is_there else trail.next()
	var at := trail.at
	if pose.gate != null and not pose.gate.is_same(next):
		if pose.gate.encloses(at):
			pose.steps.append_array(pose.gate.way_out(at))
			at = pose.gate.outside
		pose.steps.append_array(pose.gate.around(at, then))
		if pose.steps.is_empty():
			pose.gate = null
	if next != null:
		if not next.encloses(at):
			pose.steps.append_array(next.around(at, next.outside))
			pose.steps.append_array([next.outside, next.inside])
		pose.gate = next
	if is_there and trail.at != goal:
		pose.steps.append(goal)


static func _take_steps(pose: Pose, length: float) -> void:
	while length > 0.0 and not pose.steps.is_empty():
		var step := pose.trail.at.distance_to(pose.steps[0])
		pose.trail.at = pose.trail.at.move_toward(pose.steps[0], length)
		if step > length:
			return
		pose.trail.at = pose.steps.pop_front()
		length -= step


## Steps of their own are at their own pace, and a little faster when it's farther. In fast time
## they have to be there within a tick.
func _step_speed(id: String, top: float, pose: Pose) -> float:
	var length := 0.0
	var at := pose.trail.at
	for step in pose.steps:
		length += at.distance_to(step)
		at = step
	if top == INF and _model.speed["mode"] == "fast":
		return maxf(length / _model.seconds_per_tick(), SLOWEST_STEP)
	var person := bodies[id] as Person
	if person == null:
		return OWN_PACE
	var villager := _model.villagers[id]
	person.has_empty_hands = _comes_with_empty_hands(id)
	var most := person.set_gait(_goes_by(villager, villager.doing), pose.trail.carrying(), false)
	return most if length > FAR_STEPS else most / Person.Moves.FASTEST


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
	person.has_empty_hands = _comes_with_empty_hands(id)
	return person.set_gait(
		_goes_by(villager, villager.doing), pose.trail.carrying(), way == RUN and is_in_a_hurry
	)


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
		_look_at_company(id, delta, camera)
	body.rotation.y = pose.facing
	# A floor is flat, and so is the ground without a function.
	person.stand_on(Callable() if pose.up > 0.0 else _model.hills.height_at)
	# Nobody hugs the air.
	if pose.pair == null and not person.takes_two(villager.gesture):
		person.gesture(villager.gesture)
	_do_together(id, person, delta)
	var is_there := pose.trail.is_there()
	var doing := villager.doing
	var seat := 0.0
	if pose.stand != null and pose.trail.at == pose.stand.at and not pose.stand.doing.is_empty():
		doing = pose.stand.doing
		seat = pose.stand.seat
	if id in _in_wreck and not _is_ready_for_bed(pose):
		doing = ""  # nobody lies down before they're at their blanket
	doing = _in_their_rhythm(id, person, doing, delta)
	if pose.speed > 0.0:
		doing = _goes_by(villager, doing)
	person.has_empty_hands = _comes_with_empty_hands(id)
	var carrying := villager.carrying if is_there else pose.trail.carrying()
	person.act(doing, carrying, _speed_of(id, pose, doing), seat)
	var distance := _distance(camera, feet)
	_hold_stance(id, person, distance)
	_react(pose, villager, person, delta)
	person.advance(delta, distance)


## Somebody in the crane's wheel or behind the ore cart walks, though their stand is what moves.
func _speed_of(id: String, pose: Pose, doing: String) -> float:
	var is_taken_along := pose.stand != null and pose.stand.goes_along and doing in Person.TRAVELS
	return pace_of(id, doing) if is_taken_along and is_at_their_stand(id) else pose.speed


## What they do, or "" while they rest for a moment.
func _in_their_rhythm(id: String, person: Person, doing: String, delta: float) -> String:
	if doing not in Rhythm.HARD or _poses[id].speed > 0.0 or _model.is_fast():
		person.tempo = 1.0
		_rhythm.leave(id)
		return doing
	person.tempo = _rhythm.go(id, delta)
	return "" if _rhythm.is_resting(id) else doing


## Whoever has the cart pulls it on their way, whatever they're on their way to.
static func _goes_by(villager: ViewModel.Villager, doing: String) -> String:
	return Person.PULL if villager.has_cart else doing


## Nobody brings their fishing rod to a funeral. The sim keeps what they have. Whoever works at
## something meanwhile needs their tools. With the cart, what they have is in it.
func _comes_with_empty_hands(id: String) -> bool:
	if id in _model.lantern_boats.get("by", []) or _model.villagers[id].has_cart:
		return true
	var is_big: bool = (
		not _model.funeral.is_empty()
		or _model.tick >= _model.wedding.get("start_tick", INF) - SETS_OFF
	)
	var doing := _model.villagers[id].doing
	return is_big and (doing in Person.TRAVELS or doing in BIG_DAYS or doing in ["", MOURN])


## Only close by, where one can see it.
func _hold_stance(id: String, person: Person, distance: float) -> void:
	var villager := _model.villagers[id]
	var stance := Company.stance(villager)
	var other := bodies.get(stance[1]) as Person
	if other != null:
		var is_near := person.position.distance_to(other.position) <= Company.SEEN_WITHIN
		other = other if other.visible and is_near else null
	var is_seen := distance < Person.NEAR and not _model.is_fast()
	if Company.is_with_him(id, _model):
		is_seen = false  # they look at him
	if not is_seen or other == null and stance[0] != Company.GRIEF:
		person.hold("")
	else:
		person.hold(stance[0], other)


func _react(pose: Pose, villager: ViewModel.Villager, person: Person, delta: float) -> void:
	if pose.reaction.is_empty():
		return
	pose.reacts_in -= delta
	if pose.reacts_in <= 0.0:
		if pose.pair == null and villager.gesture.is_empty() and villager.doing != SLEEP:
			person.react(pose.reaction)
		pose.reaction = ""


func _is_ready_for_bed(pose: Pose) -> bool:
	var is_turned := absf(angle_difference(pose.facing, pose.stand.facing)) < 0.1
	return pose.trail.at == pose.stand.at and is_turned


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
	for place: Array in places:
		if solids.holds(Vector2(place[0].x, place[0].z)):
			pose.tried = word  # there's no room for it between them
			return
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
func _look_at_company(id: String, delta: float, camera: Camera3D) -> void:
	var pose := _poses[id]
	var villager := _model.villagers[id]
	pose.looks_for -= delta
	if pose.looks_for > 0.0:
		var way := pose.looks_at - Vector2(pose.feet.x, pose.feet.z)
		pose.facing = _turned(pose.facing, atan2(way.x, way.y), delta)
	elif pose.pair != null:
		pose.facing = _turned(pose.facing, deg_to_rad(pose.pair.places[id][1]), delta)
	elif not pose.beside.is_empty():
		pose.facing = _turned(pose.facing, pose.beside[1], delta)
	elif pose.stand != null and pose.stand.seat > 0.0:  # nobody turns round on a bench to talk
		pose.facing = _turned(pose.facing, pose.stand.facing, delta)
	elif Company.is_with_him(id, _model):
		var way := camera.global_position - pose.feet
		pose.facing = _turned(pose.facing, atan2(way.x, way.z), delta)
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
