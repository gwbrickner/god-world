extends SceneTree
## Every model the PC app has, in the app's own view, on hills, with everything that can change
## changing: buildings go up, crops grow, places run out, night falls, hearths and lamps go on
## and off. For looking at it on a real screen. It takes about a minute, and then starts again.
##
##   godot --path sim -s "$PWD/tests/sim/model_show.gd"
##   godot --path sim -s "$PWD/tests/sim/model_show.gd" -- --shots <folder>   [above night]
## The second one takes pictures, all or only these, and quits.
##
## The app's keys fly the camera. It needs a project that was imported once. Every 5 seconds it
## prints the milliseconds a frame takes.

const Content := preload("res://content.gd")
const IslandView := preload("res://client/island_view.gd")
const ViewModel := preload("res://client/view_model.gd")

const ISLAND := 60.0
const ROUND_SECONDS := 60.0
const SNAPSHOTS_PER_SECOND := 4.0
const REPORT_SECONDS := 5.0
const SPEED := {"mode": "normal", "until_tick": null, "until_text": null}
const FIELD_STATES := ["empty", "planted", "growing", "ripe"]
const GRID := 60
const CELL := 2.0

## Finished buildings: which one, and where.
const BUILT := [
	["house", Vector2(-10, -12)],
	["house", Vector2(24, -4)],
	["house", Vector2(26, 6)],
	["house", Vector2(-22, -6)],
	["house", Vector2(-4, -32)],
	["storehouse", Vector2(-26, -18)],
	["workshop", Vector2(0, -20)],
	["bakery", Vector2(12, -20)],
	["drying_rack", Vector2(10, 2)],
	["field", Vector2(-14, 22)],
	["field", Vector2(-24, 14)],
]
## The ones that go up, all at once.
const GROWING := ["house", "storehouse", "workshop", "bakery", "drying_rack", "field"]
## Where the pictures are taken from, and what they look at.
const SHOTS := {
	"above": [Vector3(0, 45, 55), Vector3(0, 0, 4)],
	"village": [Vector3(-2, 9, 14), Vector3(0, 1, -10)],
	"home": [Vector3(-3, 5, -3), Vector3(-10, 3, -12)],
	"growing": [Vector3(4, 13, 53), Vector3(4, 1, 35)],
	"fields": [Vector3(-15, 8, 32), Vector3(-19, 0, 17)],
	"quarry": [Vector3(20, 8, -20), Vector3(30, 1, -30)],
	"fishing": [Vector3(8, 7, 44), Vector3(0, 0, 52)],
	"forest": [Vector3(-24, 9, 38), Vector3(-35, 1, 25)],
	"coast": [Vector3(-62, 16, 62), Vector3(-30, 0, 20)],
	"beach": [Vector3(-27, 7, 36), Vector3(-38, -1, 47)],
	"store": [Vector3(2, 6, -2), Vector3(10, 2, -8)],
	"night": [Vector3(-2, 9, 14), Vector3(0, 1, -10)],
}
## How far into the round the pictures are taken.
const SHOT_AT := 0.4
const NIGHT_AT := 0.97

var _model := ViewModel.new()
var _seconds := 0.0
var _until_snapshot := 0.0
var _frames := 0
var _tick := 0


func _init() -> void:
	_model.apply("welcome", {"time_text": "", "speed": SPEED}, 0)
	_model.apply("world_static", _island(), 0)
	_model.apply("ground", _hills(), 0)
	_model.apply("graves", {"graves": range(3).map(_grave)}, 0)
	_model.apply("snapshot", _snapshot(SHOT_AT), 0)
	root.add_child(IslandView.new(_model))
	var arguments := OS.get_cmdline_user_args()
	if "--shots" in arguments:
		_take_shots(arguments[arguments.find("--shots") + 1])


func _process(delta: float) -> bool:
	if "--shots" in OS.get_cmdline_user_args():
		return false
	_model.advance(delta)
	_seconds += delta
	_until_snapshot -= delta
	_frames += 1
	if _until_snapshot <= 0.0:
		_until_snapshot = 1.0 / SNAPSHOTS_PER_SECOND
		_tick += 1
		_model.apply("snapshot", _snapshot(fposmod(_seconds / ROUND_SECONDS, 1.0)), _tick)
	if fmod(_seconds, REPORT_SECONDS) < delta:
		print("%.2f ms a frame" % (REPORT_SECONDS * 1000.0 / _frames))
		_frames = 0
	return false


func _take_shots(folder: String) -> void:
	await process_frame
	await process_frame
	var camera := root.get_camera_3d()
	# Only these, or all of them without any.
	var wanted := OS.get_cmdline_user_args().slice(2)
	for shot: String in SHOTS:
		if not wanted.is_empty() and shot not in wanted:
			continue
		camera.position = SHOTS[shot][0]
		camera.look_at(SHOTS[shot][1])
		if shot == "night":
			_model.apply("snapshot", _snapshot(NIGHT_AT), 1)
			await create_timer(3.0).timeout
		for i in 3:
			await process_frame
		root.get_texture().get_image().save_png(folder.path_join("%s.png" % shot))
	quit()


## The places every world starts with, and one of each building.
func _island() -> Dictionary:
	var places := Content.load_all("places").map(
		func(place: Dictionary) -> Dictionary:
			var known := {}
			for field: String in ["id", "label", "x", "z", "radius", "provides"]:
				known[field] = place[field]
			return known
	)
	for i in BUILT.size():
		var kind: Dictionary = Content.load_object("buildings", BUILT[i][0])
		var at: Vector2 = BUILT[i][1]
		var size := Vector2(kind["footprint"]["w"], kind["footprint"]["d"])
		(
			places
			. append(
				{
					"id": "%s_%d" % [kind["id"], i],
					"label": kind["label"],
					"x": at.x,
					"z": at.y,
					"radius": size.length() / 2.0,
					"provides": kind["place"]["provides"],
					"building": kind["id"],
					"w": size.x,
					"d": size.y,
				}
			)
		)
	return {
		"island_radius": ISLAND,
		"places": places,
		"villagers": [{"id": "ana", "name": "Ana Reed", "family": "reed"}],
	}


## Soft waves, and the beach. Level under each place, as the sim makes it.
func _hills() -> Dictionary:
	var heights := []
	for i in GRID * GRID:
		var at := Vector2(i % GRID + 0.5, i / GRID + 0.5) * CELL - Vector2(ISLAND, ISLAND)
		var closest := at
		for place: Dictionary in _model.places:
			var middle := Vector2(place["x"], place["z"])
			if at.distance_to(middle) <= place["radius"] + 2.0:
				closest = middle
		var inland := clampf((ISLAND - closest.length()) / 8.0, 0.0, 1.0)
		var wave := 120.0 + 60.0 * (sin(closest.x / 11.0) + cos(closest.y / 13.0))
		heights.append(-100 if at.length() >= ISLAND else roundi(wave * inland))
	return {"size": GRID, "cell": CELL, "heights": heights, "trodden": [], "water": []}


func _grave(i: int) -> Dictionary:
	return {
		"id": "g%d" % i,
		"name": "Oskar Fenn",
		"age": 70,
		"cause": "old_age",
		"x": -4 - 2 * i,
		"z": 12
	}


## `share` is how far into the round it is, from 0 to 1.
func _snapshot(share: float) -> Dictionary:
	var fields := []
	var houses := []
	for i in _model.places.size():
		var place: Dictionary = _model.places[i]
		if place.get("building") == "field":
			var state := int(share * 4.0 + i) % FIELD_STATES.size()
			fields.append({"place": place["id"], "state": FIELD_STATES[state]})
		if "sleep" in place["provides"]:
			var is_on := fmod(share * 3.0 + i * 0.5, 1.0) < 0.6
			houses.append({"place": place["id"], "hearth": is_on, "lamp": not is_on or i % 2 == 0})
	var hour := 12.0 + 11.9 * share
	var resources := {}
	for place in Content.load_all("places"):
		if "amount" in place.get("resource", {}):
			resources[place["id"]] = int(place["resource"]["amount"] * (1.0 - share))
	return {
		"time_text": "summer day 1, year 1, %02d:%02d" % [hour, fmod(hour, 1.0) * 60.0],
		"speed": SPEED,
		"villagers": [{"id": "ana", "x": 2.5, "z": 2.5, "activity": "", "needs": {}}],
		"stores": {"food_store": {"food": 0 if share > 0.8 else 9}},
		"resources": resources,
		"projects": GROWING.map(_project.bind(share)),
		"fields": fields,
		"houses": houses,
	}


func _project(kind: String, share: float) -> Dictionary:
	var content := Content.load_object("buildings", kind)
	var stages: Array = content["stages"]
	var progress := fmod(share + GROWING.find(kind) * 0.15, 1.0)
	var stage := mini(int(progress * stages.size()), stages.size() - 1)
	return {
		"id": "site_%s" % kind,
		"building": kind,
		"label": content["label"],
		"x": -18 + 9 * GROWING.find(kind),
		"z": 36,
		"w": content["footprint"]["w"],
		"d": content["footprint"]["d"],
		"stage": stage,
		"stage_label": stages[stage],
		"progress": progress,
	}
