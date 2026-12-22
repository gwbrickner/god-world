extends SceneTree
## Everything villagers do in the PC app, and the awkward cases, in about two minutes: cut off
## halfway, on a slope, gestures, at their work, the three ways to walk, fast speed, two of whom
## one leaves, and what the app doesn't know. For looking at it on a real screen. It starts again
## at the end.
##
##   godot --path sim -s "$PWD/tests/sim/people_show.gd"
##   godot --path sim -s "$PWD/tests/sim/people_show.gd" -- --shots <folder> --only 7 8 9
##
## `--shots` takes a picture of each scene and quits. `--only` shows only these scenes, counted
## from 0. Everybody is named after what they do. Space goes to the next scene, and until then
## the keys and the right mouse button fly the camera. It needs a project that was imported once.
## For each scene it prints the milliseconds a frame takes.

const Content := preload("res://content.gd")
const IslandView := preload("res://client/island_view.gd")
const ViewModel := preload("res://client/view_model.gd")

const SPEED := {"mode": "normal", "until_tick": null, "until_text": null}
const BODIES := ["adult", "elder", "child", "small_child"]
const TRADES := [
	"woodcutter", "stonecutter", "gatherer", "fisher", "farmer", "toolmaker", "builder", "healer"
]
const ITEMS := ["wood", "stone", "clay", "fibre", "ore", "tool", "food", "lamp_oil"]
const FAMILIES := ["fenn", "holt", "reed", "alder", "marsh"]
const GRID := 60
const CELL := 2.0
const ACROSS := 9
const APART := 2.2
const ROWS_FROM := Vector2(-8.8, 21.0)
const SLOPE_FROM := Vector2(28.0, 14.0)

## What each scene is called, how long it takes, how often a snapshot comes, and where the
## camera is and looks.
const SCENES := [
	["Every movement, in every size", 12.0, 1.0, Vector3(0, 7.5, 32), Vector3(0, 0, 24.6)],
	[
		"Everybody is cut off halfway, again and again",
		8.0,
		0.7,
		Vector3(0, 6, 31),
		Vector3(0, 0, 24)
	],
	["On a steep slope", 6.0, 1.0, Vector3(34.5, 9.5, 28), Vector3(34.5, 3, 20.5)],
	["Every gesture, on top of something else", 9.0, 3.0, Vector3(0, 6, 31), Vector3(0, 0, 24.4)],
	["They step up to their work", 12.0, 3.0, Vector3(-27, 6, 14), Vector3(-32, 0, 4)],
	[
		"The same at the shore and at a building site",
		12.0,
		3.0,
		Vector3(1, 6, 43),
		Vector3(6.5, 0, 50.5)
	],
	["Everybody carries something", 7.0, 2.0, Vector3(0, 4.5, 11), Vector3(0, 0, 3)],
	["Way A: a brisk walk, a bit behind the sim", 14.0, 5.0, WALK_FROM, WALK_TO],
	["Way B: the same, but children run", 14.0, 5.0, WALK_FROM, WALK_TO],
	["Way C: with the sim, so feet slide", 14.0, 5.0, WALK_FROM, WALK_TO],
	["Fast speed", 6.0, 0.8, Vector3(0, 16, 26), Vector3(0, 0, 0)],
	[
		"Two hug, and then one leaves too early",
		11.0,
		1.0,
		Vector3(3.4, 2, 11.5),
		Vector3(3.4, 0.7, 7.5)
	],
	[
		"A word, a body and an item nobody knows",
		5.0,
		1.0,
		Vector3(3.2, 1.6, 11),
		Vector3(3.2, 0.7, 8)
	],
	[
		"At the trees, and into a field by its gap",
		30.0,
		3.0,
		Vector3(-24, 6, 33),
		Vector3(-34, 0, 18)
	],
]
const WALK_FROM := Vector3(-8, 5, 33)
const WALK_TO := Vector3(-9, 0, 25)
## The scenes that show one of the ways to walk (look/walking.json). The others have the one
## that's set there.
const WAYS := {7: "A", 8: "B", 9: "C"}
const ON_SLOPE := 2
const CUT_OFF := 1
const GESTURES := 3
const FAST := 10
## Who works where: the place, and what they do there.
const WORKERS := [
	["berry_bushes", "gather"],
	["berry_bushes", "gather"],
	["berry_bushes", "gather"],
	["berry_bushes", "gather"],
	["field_1", "plant"],
	["field_1", "harvest"],
	["field_1", "dig"],
	["workshop_1", "craft"],
	["well", "tend"],
	["house_1", "tend"],
]
const AT_THE_TREES := [
	["forest_1", "chop"],
	["forest_1", "chop"],
	["field_1", "harvest"],
	["field_1", "plant"],
	["forest_1", "chop"],
	["forest_1", "chop"],
]
const AT_THE_SHORE := [
	["fishing_spot", "fish"],
	["fishing_spot", "fish"],
	["site_1", "build"],
	["site_1", "build"],
	["site_1", "chop"],
]


## Shows everybody's name. In the app it's only the one next to the mouse.
class AllNames:
	extends Node
	var view: IslandView

	func _process(_delta: float) -> void:
		for body: Node3D in view.bodies.values():
			body.get_child(0).visible = true


var _model := ViewModel.new()
var _view: IslandView
var _title := Label.new()
var _words: Array = []
var _gestures: Array = []
var _order: Array = range(SCENES.size())
var _scene := -1
var _seconds := 0.0
var _until_snapshot := 0.0
var _count := 0  # snapshots in this scene
var _frames := 0
var _tick := 0
var _was_space := false
var _folder := ""
var _way := ""  # to walk, as it's set for the app


func _init() -> void:
	_words = _keys_of("moves")
	_gestures = _keys_of("gestures")
	_model.apply("welcome", {"time_text": "", "speed": SPEED}, 0)
	_view = IslandView.new(_model)
	root.add_child(_view)
	_way = _view._crowd.way
	var names := AllNames.new()
	names.view = _view
	names.process_priority = 1  # after the view
	root.add_child(names)
	var layer := CanvasLayer.new()
	_title.position = Vector2(24, 16)
	_title.add_theme_font_size_override("font_size", 30)
	_title.add_theme_color_override("font_outline_color", Color.BLACK)
	_title.add_theme_constant_override("outline_size", 8)
	layer.add_child(_title)
	root.add_child(layer)
	var arguments := OS.get_cmdline_user_args()
	if "--only" in arguments:
		var only := arguments.slice(arguments.find("--only") + 1)
		_order = Array(only).map(func(number: String) -> int: return number.to_int())
	if "--shots" in arguments:
		_folder = arguments[arguments.find("--shots") + 1]


func _process(delta: float) -> bool:
	var is_space := Input.is_physical_key_pressed(KEY_SPACE)
	var is_over: bool = _scene < 0 or _seconds >= SCENES[_scene][1]
	if is_over or is_space and not _was_space:
		if _frames > 0:
			print("%s: %.2f ms a frame" % [SCENES[_scene][0], _seconds * 1000.0 / _frames])
		if not _folder.is_empty() and _scene == _order[-1]:
			return true
		_begin(_order[(_order.find(_scene) + 1) % _order.size()])
	_was_space = is_space
	# Software drawing is slow, so for pictures the time goes on evenly.
	var step := 0.35 if not _folder.is_empty() else delta
	_seconds += step
	_frames += 1
	_until_snapshot -= step
	if _until_snapshot <= 0.0:
		_until_snapshot += SCENES[_scene][2]
		_tick += 1
		_count += 1
		_model.apply("snapshot", _snapshot(), _tick)
	_model.advance(step)
	if not _folder.is_empty():
		_view.set_process(false)  # it would get the real time
		_view._process(step)
	return false


static func _keys_of(file: String) -> Array:
	var data := FileAccess.get_file_as_string("res://client/look/%s.json" % file)
	return JSON.parse_string(data).keys()


func _begin(scene: int) -> void:
	_scene = scene
	_seconds = 0.0
	_until_snapshot = 0.0
	_frames = 0
	_count = 0
	_title.text = SCENES[scene][0]
	_view._crowd.way = WAYS.get(scene, _way)
	# As after a gap: everybody is put where they belong.
	_tick += 10
	_model.apply("world_static", _island(), _tick)
	_model.apply("ground", _hills(), _tick)
	var camera := root.get_camera_3d()
	if camera != null:
		camera.look_at_from_position(SCENES[scene][3], SCENES[scene][4])
	if not _folder.is_empty():
		_take(scene)


func _take(scene: int) -> void:
	while _seconds < SCENES[scene][1] * 0.8:
		await process_frame
	root.get_texture().get_image().save_png(_folder.path_join("people_%d.png" % scene))


func _island() -> Dictionary:
	var places := []
	for id: String in ["well", "berry_bushes", "fishing_spot", "forest_1"]:
		var place: Dictionary = Content.load_object("places", id)
		var known := {}
		for field: String in ["id", "label", "x", "z", "radius", "provides"]:
			known[field] = place[field]
		places.append(known)
	var built := {
		"house": Vector2(-20, -12), "field": Vector2(-32, 6), "workshop": Vector2(-28, -8)
	}
	for kind: String in built:
		var size: Dictionary = Content.load_object("buildings", kind)["footprint"]
		(
			places
			. append(
				{
					"id": kind + "_1",
					"label": kind,
					"x": built[kind].x,
					"z": built[kind].y,
					"radius": Vector2(size["w"], size["d"]).length() / 2.0,
					"provides": [],
					"building": kind,
					"w": size["w"],
					"d": size["d"],
				}
			)
		)
	return {"island_radius": 60.0, "places": places, "villagers": _people().map(_introduced)}


## Level around the well and the places, and a slope of 20 degrees in the southeast.
func _hills() -> Dictionary:
	var heights := []
	for i in GRID * GRID:
		var at := (Vector2(i % GRID + 0.5, i / GRID + 0.5) - Vector2(GRID, GRID) / 2.0) * CELL
		var up := clampf(at.x - 26.0, 0.0, 22.0) * tan(deg_to_rad(20.0)) if at.y > 10.0 else 0.0
		heights.append(-100 if at.length() >= 60.0 else roundi(up * 100.0))
	return {"size": GRID, "cell": CELL, "heights": heights, "trodden": [], "water": []}


func _introduced(one: Dictionary) -> Dictionary:
	var number: int = one["number"]
	var known := {
		"id": one["id"],
		"name": one.get("called", one.get("doing", "")),
		"family": FAMILIES[number % FAMILIES.size()],
	}
	if not one.get("is_old_sim", false):
		var body: String = one.get("body", BODIES[0])
		known["looks"] = {"skin": number % 5 + 1, "hair": number % 4 + 1, "body": body}
	return known


func _snapshot() -> Dictionary:
	var villagers := []
	for one: Dictionary in _people():
		var entry := {"id": one["id"], "activity": "", "needs": {}, "place": one.get("place")}
		var at: Vector2 = one["at"]
		entry.merge({"x": at.x, "z": at.y})
		for field: String in ["doing", "gesture", "carrying", "inside", "trade"]:
			if field in one:
				entry[field] = one[field]
		villagers.append(entry)
	var site := {
		"id": "site_1",
		"building": "house",
		"label": "house",
		"x": 12,
		"z": 48,
		"w": 6,
		"d": 5,
		"stage": 1,
		"stage_label": "walls",
		"progress": 0.5
	}
	var speed := SPEED.merged({"mode": "fast" if _scene == FAST else "normal"}, true)
	return {
		"time_text": "",
		"speed": speed,
		"villagers": villagers,
		"projects": [site],
		"resources": {"forest_1": 300}
	}


## Who's there in this scene, right now.
func _people() -> Array:
	var scenes: Array[Callable] = [
		_in_rows,
		_in_rows,
		_in_rows,
		_with_gestures,
		_at_work.bind(WORKERS),
		_at_work.bind(AT_THE_SHORE),
		_on_a_walk.bind(ITEMS.size(), 1.2, true),
		_side_by_side,
		_side_by_side,
		_side_by_side,
		_on_a_walk.bind(20, 12.0, false),
		_two_and_two,
		_strangers,
		_at_work.bind(AT_THE_TREES),
	]
	return scenes[_scene].call()


func _in_rows() -> Array:
	var from := SLOPE_FROM if _scene == ON_SLOPE else ROWS_FROM
	return range(_words.size()).map(
		func(i: int) -> Dictionary:
			var word := i + _count * 5 if _scene == CUT_OFF else i
			return {
				"id": "row_%d" % i,
				"number": i,
				"called": _words[i] if _scene != CUT_OFF else " ",
				"at": from + Vector2(i % ACROSS, i / ACROSS) * APART,
				"doing": _words[word % _words.size()],
				"trade": TRADES[i % TRADES.size()],
				"body": BODIES[i % BODIES.size()] if _scene != 0 else BODIES[(i / 2) % 4],
			}
	)


## Every gesture on top of a movement that goes on: standing, walking, sitting, working.
func _with_gestures() -> Array:
	var under := ["stand", "think", "sit", "chop", "carry"]
	return range(_gestures.size()).map(
		func(i: int) -> Dictionary:
			return {
				"id": "gesture_%d" % i,
				"number": i,
				"called": "%s, %s" % [_gestures[i], under[i % under.size()]],
				"at": ROWS_FROM + Vector2(i % ACROSS, i / ACROSS) * APART,
				"doing": under[i % under.size()],
				"gesture": _gestures[i] if _count % 2 == 1 else "",
				"trade": TRADES[i % TRADES.size()],
			}
	)


## Four of them cross the grass as fast as the sim's people do, and then stand there.
func _side_by_side() -> Array:
	return range(BODIES.size()).map(
		func(i: int) -> Dictionary:
			var has_begun := _count > 1
			return {
				"id": "side_%d_%d" % [_scene, i],
				"number": i,
				"at": Vector2(-16.0 + (15.0 if has_begun else 0.0), 23.0 + i * 1.3),
				"doing": "walk" if _count <= 2 else "think",
				"called": BODIES[i],
				"trade": TRADES[i],
				"body": BODIES[i],
			}
	)


## They come from a few metres away, as far from the middle of a place as the sim keeps them.
func _at_work(workers: Array) -> Array:
	var places := {"site_1": {"x": 12, "z": 48, "radius": 3.9}}
	for place: Dictionary in _model.places:
		places[place["id"]] = place
	return range(workers.size()).map(
		func(i: int) -> Dictionary:
			var place: Dictionary = places.get(workers[i][0], {"x": 0, "z": 0, "radius": 1})
			var way := Vector2.from_angle(0.4 + i * 1.1)
			var out: float = place["radius"] + 0.5 + (3.0 if _count <= 1 else 0.0)
			return {
				"id": "worker_%d_%d" % [_scene, i],
				"number": i,
				"at": Vector2(place["x"], place["z"]) + way * out,
				"place": null if _count <= 1 else workers[i][0],
				"doing": "walk" if _count <= 1 else workers[i][1],
				"called": workers[i][1],
				"trade": TRADES[i % TRADES.size()],
			}
	)


## Round and round the well, so many metres in each snapshot.
func _on_a_walk(count: int, metres: float, has_load: bool) -> Array:
	return range(count).map(
		func(i: int) -> Dictionary:
			var radius := 4.0 + (i % 3) * 2.0
			var way := TAU * i / count + _count * metres / radius
			var one := {
				"id": "walker_%d_%d" % [_scene, i],
				"number": i,
				"at": Vector2.from_angle(way) * radius,
				"doing": "carry" if has_load else "walk",
				"trade": TRADES[i % TRADES.size()],
				"called": ITEMS[i % ITEMS.size()] if has_load else " ",
				"body": BODIES[0] if has_load else BODIES[i % BODIES.size()],
			}
			if has_load:
				one["carrying"] = ITEMS[i]
			return one
	)


func _two_and_two() -> Array:
	var has_left := _count > 8
	var word := "" if _count in [1, 7] else "hug"
	return [
		{"id": "stays", "number": 1, "at": Vector2(2, 8), "doing": "talk", "gesture": word},
		{
			"id": "leaves",
			"number": 2,
			"at": Vector2(3.4 + (_count - 8) * 1.0 if has_left else 3.4, 8),
			"doing": "walk" if has_left else "talk",
			"called": "leaves",
			"gesture": word,
		},
		{"id": "child", "number": 3, "at": Vector2(5, 6), "doing": "talk", "body": "child"},
		{"id": "elder", "number": 4, "at": Vector2(6, 6.8), "doing": "talk", "body": "elder"},
	]


func _strangers() -> Array:
	return [
		{"id": "s1", "number": 1, "at": Vector2(1, 8), "doing": "juggle", "called": "juggle"},
		{
			"id": "s2",
			"number": 2,
			"at": Vector2(2.5, 8),
			"doing": "carry",
			"carrying": "moon",
			"called": "carries a moon",
		},
		{"id": "s3", "number": 3, "at": Vector2(4, 8), "called": "older sim", "is_old_sim": true},
		{"id": "s4", "number": 4, "at": Vector2(5.5, 8), "called": "a giant", "body": "giant"},
	]
