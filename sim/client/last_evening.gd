extends Node3D
## Somebody old says goodbye (#533, decision 0064). In the evening they sit down by the well or in
## front of their door and fall asleep, whoever is near looks up, and their hat or their cane stays
## there until the funeral. What one sees of it is the artist's (look/farewell.gd).
##
## The sim says who, when and where (`farewell`), and at that minute they're gone from the snapshot.
## So this keeps them for the seconds that it takes.

const Bench := preload("res://client/bench.gd")
const Crowd := preload("res://client/crowd.gd")
const Farewell := preload("res://client/look/farewell.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const Person := preload("res://client/person.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const Stars := preload("res://client/stars.gd")
const ViewModel := preload("res://client/view_model.gd")
const Workplaces := preload("res://client/workplaces.gd")

const WELL := "well"
const OLD_AGE := "old_age"
const STORM := "storm"
## So many minutes after it a client may still show it. Later there's only what stays.
const LATE := 4
## A death longer ago than this has had its funeral, in minutes.
const LONG_AGO := 2880
## Next to the door, and beside the well where there's no bench, in metres.
const BY_THE_DOOR := Vector3(0.85, 0.0, 0.35)
const BY_THE_WELL := 1.0
## For whoever connects later, nobody knows what they wore, and then it's a cane.
const SOMEBODY_OLD := {"size": "elder"}

## What stays of each until their funeral: villager id -> Farewell.
var farewells: Dictionary[String, Farewell] = {}

var _library: ModelLibrary
var _coming := {}  # as in the snapshot, while it's there
var _star := {}  # what the stars want to know of them
var _who := {}  # what they wore, as in look/people.gd
var _home := ""  # the place that they were last in
var _person: Person  # who's falling asleep right now, or null
var _light: Farewell  # of the one that goes up right now, or null
var _time := 0.0  # since then, in seconds
var _was_noticed := false
var _dark := ""  # whose stars are still waiting for their light
var _in_bed := {}  # id -> true: nothing of theirs stays outside
var _seen := []
var _visit := -1


func use_library(library: ModelLibrary) -> void:
	_library = library
	for farewell: Farewell in farewells.values():
		farewell.queue_free()
	farewells.clear()
	_light = null
	_seen = []


## Whether the bench by the well is theirs, and other people get up.
func needs_the_bench() -> bool:
	return _coming.get("place", "") == WELL or not farewells.is_empty()


## Once a frame, before the crowd. `square` is what stands around the well, or null.
func go(
	delta: float,
	model: ViewModel,
	crowd: Crowd,
	shapes: Dictionary,
	square: Node3D,
	stars: Stars,
	camera: Camera3D
) -> void:
	if _library.people() == null:
		return  # the models aren't there
	var is_cut_off := _visit != model.visit or model.is_fast() or not farewells.has(_dark)
	if is_cut_off:
		_light_up(_dark, stars)
	if _visit != model.visit:
		_visit = model.visit
		_coming = {}
	if not _coming.is_empty() and _coming["villager_id"] not in model.villagers:
		_fall_asleep(model, crowd, shapes, square, stars)
	_coming = model.farewell
	_seat(model, crowd, shapes, square)
	_go_on(delta, crowd, camera)
	_show_what_stays(model, shapes, square)


## Their stars don't wait any more: the light is there, or it won't come, because he has left the
## world, reconnected or gone on to fast speed meanwhile.
func _light_up(id: String, stars: Stars) -> void:
	if not id.is_empty() and id == _dark:
		_dark = ""
		stars.welcome(id)


func _seat(model: ViewModel, crowd: Crowd, shapes: Dictionary, square: Node3D) -> void:
	var id: String = _coming.get("villager_id", "")
	var stand: Workplaces.Stand = null
	if id in model.villagers:
		var villager := model.villagers[id]
		var known: Dictionary = model.people.get(id, {})
		_home = villager.place
		_star = {"id": id, "trade": villager.trade, "age": known.get("age", 70)}
		if known.get("partner") is Dictionary:
			_star["partner"] = known["partner"]["villager_id"]
		if crowd.bodies.get(id) is Person:
			var who: Dictionary = (crowd.bodies[id] as Person).who
			_who = _library.people().dressed(who, model.date()["season"])
		if not _coming["is_inside"]:
			stand = place_for(_coming.get("place", ""), model, shapes, square)
	crowd.seat_last({} if stand == null else {id: stand})


## Where somebody sits down for the last time at this place, always the same: on the bench by the
## well, or on the ground beside the well or next to the door. Null for a place that isn't there.
static func place_for(
	place: String, model: ViewModel, shapes: Dictionary, square: Node3D
) -> Workplaces.Stand:
	var shape := shapes.get(place) as PlacedModel
	if shape == null:
		return null
	var stand := Workplaces.Stand.new()
	stand.doing = "sit"
	var bench := Bench.find(square) if place == WELL else null
	if bench != null:
		var spot := (
			(bench.find_children("seat*", "Node3D", true, false)[0] as Node3D).global_transform
		)
		stand.at = Vector2(spot.origin.x, spot.origin.z)
		stand.facing = atan2(spot.basis.z.x, spot.basis.z.z)
		stand.seat = Bench.HIGH
	else:
		var at := Vector3(0.0, 0.0, shape.size().end.z + BY_THE_WELL)
		if shape.door() != null:
			at = shape.door().position + BY_THE_DOOR
		var there := shape.transform * at
		var out := shape.transform.basis.z
		stand.at = Vector2(there.x, there.z)
		stand.facing = atan2(out.x, out.z)
	stand.level = model.hills.height_at(stand.at.x, stand.at.y) + stand.seat
	return stand


## They're gone from the snapshot now. In fast time nobody sees more than what stays.
func _fall_asleep(
	model: ViewModel, crowd: Crowd, shapes: Dictionary, square: Node3D, stars: Stars
) -> void:
	var id: String = _coming["villager_id"]
	if _coming["is_inside"]:
		_in_bed[id] = true
	if model.is_fast() or model.tick - int(_coming["at_tick"]) > LATE:
		return
	var house := shapes.get(_home) as PlacedModel
	var person: Person = null if _coming["is_inside"] else crowd.release(id)
	if person == null and (house == null or not _coming["is_inside"]):
		return
	# In a storm there's no star to fly to.
	var way := Vector3.ZERO
	var has_stars: bool = model.weather.get("kind", "") != STORM
	if has_stars:
		way = stars.expect(_star, model)
	_light = _new_farewell(id)
	if has_stars:
		_dark = id
		_light.arrived.connect(_light_up.bind(id, stars))
	_let_go_of_the_person()
	_time = 0.0
	_was_noticed = false
	if person == null:
		_light.begin_at(house.position + Vector3.UP * house.size().end.y, way)
		return
	_person = person
	_person.reparent(self)
	var stand := place_for(_coming.get("place", ""), model, shapes, square)
	var seat := stand.seat if stand != null else 0.0
	_person.hold("")
	_person.stop_gesture()
	_person.act("drift_off", "", 0.0, seat)
	_light.begin(_person.model, _who, way, seat)


func _new_farewell(id: String) -> Farewell:
	var farewell := Farewell.new(_library.people(), _library.materials().palette)
	add_child(farewell)
	farewells[id] = farewell
	return farewell


func _go_on(delta: float, crowd: Crowd, camera: Camera3D) -> void:
	if _light == null:
		return
	_time += delta
	if _person != null:
		_person.advance(delta, camera.global_position.distance_to(_person.position))
		if _time >= Farewell.FADED_AT:
			_let_go_of_the_person()
	if not _was_noticed and _time >= Farewell.NOTICED_AT:
		_was_noticed = true
		# Until the light is among the stars.
		var seconds := Farewell.SECONDS - Farewell.NOTICED_AT
		crowd.look_up_at(_light.place_at(0.0), Farewell.NOTICED_WITHIN, seconds)
	if _time >= Farewell.SECONDS:
		_light = null


func _let_go_of_the_person() -> void:
	if _person != null:
		_person.queue_free()
	_person = null


## It goes by the history, so whoever connects later sees it too: something of everybody who died
## of old age a short while ago and has no grave yet.
func _show_what_stays(model: ViewModel, shapes: Dictionary, square: Node3D) -> void:
	var now := [model.history.size(), model.graves, model.static_version, model.world_id, square]
	now.append_array([model.tick / 60, model.people_version, _light == null])
	if now == _seen:
		return
	_seen = now
	var here := {}
	var buried := model.graves.map(func(grave: Dictionary) -> String: return grave["id"])
	for entry: Dictionary in model.history:
		if entry["kind"] != "death" or model.tick - int(entry["tick"]) > LONG_AGO:
			continue
		for id: String in entry["villager_ids"]:
			var died: Dictionary = model.people.get(id, {}).get("died", {})
			var stand := place_for(entry.get("where", ""), model, shapes, square)
			if id not in buried and died.get("cause", "") == OLD_AGE and stand != null:
				here[id] = stand
	for id: String in farewells.keys():
		# The one that goes up right now may be there before the history says so.
		if id not in here and farewells[id] != _light:
			farewells[id].queue_free()
			farewells.erase(id)
	for id: String in here:
		if id not in farewells and id not in _in_bed:
			_leave(id, here[id])


func _leave(id: String, stand: Workplaces.Stand) -> void:
	var seat := Node3D.new()
	add_child(seat)
	seat.position = Vector3(stand.at.x, stand.level, stand.at.y)
	seat.rotation.y = stand.facing
	var who: Dictionary = (
		_who if _star.get("id", "") == id and not _who.is_empty() else SOMEBODY_OLD
	)
	_new_farewell(id).leave(seat, who, stand.seat)
	seat.queue_free()
