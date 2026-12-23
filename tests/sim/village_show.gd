extends SceneTree
## A big village in every season, hour and weather, in the app's own view: 30 houses, 30 people
## and about 200 trees. For looking at the light on a real screen, and for the frame times.
##
##   godot --path sim -s "$PWD/tests/sim/village_show.gd"
##   godot --path sim -s "$PWD/tests/sim/village_show.gd" -- --times
##   godot --path sim -s "$PWD/tests/sim/village_show.gd" -- --shots <folder> noon night
##   godot --path sim -s "$PWD/tests/sim/village_show.gd" -- --half-new
##
## The first one lets a day go by every minute, and a season with each. S, T and W go on to the
## next season, hour and weather and stay there. P takes the people away and brings them back,
## and G does it with everything that grows. It prints the milliseconds a frame takes.
## `--times` measures all of it by itself, with and without people and plants, and quits.
## `--shots` takes pictures, all of LOOKS or only these. It needs a project that was imported
## once. With `--half-new`, half of the homes are already from the Renaissance.

const Content := preload("res://content.gd")
const IslandView := preload("res://client/island_view.gd")
const ViewModel := preload("res://client/view_model.gd")

const SPEED := {"mode": "normal", "until_tick": null, "until_text": null}
const SEASONS := ["spring", "summer", "autumn", "winter"]
const WEATHERS := ["clear", "cloudy", "rain", "storm", "snow", "drought"]
const CLOCKS := [390, 720, 1170, 1380]  # morning, noon, evening, night
const HOUSES := 30
const PEOPLE := 30
const WOODS := 11
const DAY_SECONDS := 60.0
const SNAPSHOT_SECONDS := 2.0
const TRADES := ["woodcutter", "gatherer", "farmer", "stonecutter", "fisher", "builder"]
const BODIES := ["adult", "adult", "adult", "child", "elder"]
## With `--half-new`: the homes that are rebuilt, and what else is new.
const REBUILT := [1, 7, 9, 11, 12, 14, 15, 18, 20, 21, 23, 26, 28]
const NEW := {2: "print_shop", 4: "grand_house", 8: "market_hall", 10: "school"}
const GRID := 60
const CELL := 2.0

## Season, minute of the day, weather, where the camera is and what it looks at.
const VILLAGE := [Vector3(1, 6.5, 21), Vector3(-1, 1.2, 4)]
const CLOSE := [Vector3(-1, 2.4, 21), Vector3(-7, 1, 13)]
const ABOVE := [Vector3(0, 45, 60), Vector3(0, 0, 4)]
const MEADOW := [Vector3(30, 1.9, 34), Vector3(20, 0.6, 22)]
const SHORE := [Vector3(12, 3.0, 44), Vector3(26, 0.4, 56)]
const COAST := [Vector3(8, 1.6, 57.5), Vector3(24, -1.2, 62)]
const LAWN := [Vector3(30, 1.1, 34), Vector3(26, 0.3, 28)]
const BIRDS := [Vector3(4, 2, 12), Vector3.ZERO]
const BUTTERFLIES := [Vector3(30, 1.2, 34), Vector3.ZERO]
const PATH := [Vector3(6, 2.2, 16), Vector3(0, 0, 6)]
const WOOD := [Vector3(14, 1.9, 44), Vector3(22, 0.8, 49)]
const FIREFLIES := [Vector3(30, 1.2, 30), Vector3.ZERO]
const JETTY := [Vector3(30, 1.2, 30), Vector3.ONE]
const HILL := [Vector3(37, 3.2, 40), Vector3(27, 1.2, 27)]
## Both only with `--half-new`.
const SCHOOL := [Vector3(15.6, 2.9, 11.6), Vector3(21.9, 1.5, 7.9)]
const MARKET := [Vector3(13.4, 2.8, -10.0), Vector3(13.7, 1.7, -18.6)]
## Where the app opens (viewpoint.gd).
const OPENING := [Vector3.ZERO, Vector3.ZERO]
## The house with the fullest yard, from behind, with its neighbours.
const YARDS := [Vector3.ONE, Vector3.ZERO]
const LOOKS := {
	"yards": ["summer", 900, "clear", YARDS],
	"yards_autumn": ["autumn", 900, "clear", YARDS],
	"school": ["summer", 640, "clear", SCHOOL],
	"school_night": ["summer", 1380, "clear", SCHOOL],
	"market": ["summer", 640, "clear", MARKET],
	"market_night": ["summer", 1380, "clear", MARKET],
	"opening": ["summer", 720, "clear", OPENING],
	"opening_evening": ["summer", 1170, "clear", OPENING],
	"opening_night": ["summer", 1380, "clear", OPENING],
	"morning": ["summer", 390, "clear", VILLAGE],
	"noon": ["summer", 720, "clear", VILLAGE],
	"evening": ["summer", 1170, "clear", VILLAGE],
	"night": ["summer", 1380, "clear", VILLAGE],
	"spring": ["spring", 720, "clear", VILLAGE],
	"autumn": ["autumn", 720, "clear", VILLAGE],
	"winter": ["winter", 720, "clear", VILLAGE],
	"winter_night": ["winter", 1380, "snow", VILLAGE],
	"rain": ["summer", 720, "rain", VILLAGE],
	"storm": ["autumn", 1080, "storm", VILLAGE],
	"close": ["summer", 1000, "clear", CLOSE],
	"meadow": ["summer", 900, "clear", MEADOW],
	"meadow_autumn": ["autumn", 900, "clear", MEADOW],
	"meadow_winter": ["winter", 720, "snow", MEADOW],
	"shore": ["summer", 600, "clear", SHORE],
	"coast": ["summer", 1010, "clear", COAST],
	"coast_storm": ["autumn", 900, "storm", COAST],
	"birds": ["spring", 700, "clear", BIRDS],
	"butterflies": ["spring", 840, "clear", BUTTERFLIES],
	"puddles": ["summer", 700, "rain", PATH],
	"snow": ["winter", 700, "clear", PATH],
	"drought": ["summer", 780, "drought", MEADOW],
	"above_drought": ["summer", 780, "drought", ABOVE],
	"wood": ["summer", 900, "clear", WOOD],
	"wood_autumn": ["autumn", 900, "storm", WOOD],
	"fireflies": ["summer", 1330, "clear", FIREFLIES],
	"jetty": ["summer", 960, "clear", JETTY],
	"hill": ["summer", 900, "clear", HILL],
	"lawn": ["summer", 900, "clear", LAWN],
	"lawn_night": ["summer", 1400, "clear", LAWN],
	"above": ["summer", 720, "clear", ABOVE],
	"above_autumn": ["autumn", 1020, "clear", ABOVE],
	"above_night": ["summer", 1380, "clear", ABOVE],
}
## What `--times` measures: name, look, with people, with plants.
const TIMES := [
	["where it opens, noon", "opening", true, true],
	["where it opens, night", "opening_night", true, true],
	["everything, noon", "noon", true, true],
	["everything, night", "night", true, true],
	["everything, autumn storm", "storm", true, true],
	["everything, winter night with snow", "winter_night", true, true],
	["everything, from above", "above", true, true],
	["without people, noon", "noon", false, true],
	["without plants, noon", "noon", true, false],
	["without both, noon", "noon", false, false],
]
const MEASURE_SECONDS := 4.0
const SETTLE_SECONDS := 2.5

var _model := ViewModel.new()
var _view := IslandView.new(_model)
var _title := Label.new()
var _tick := 0
var _seconds := 0.0
var _until_snapshot := 0.0
var _frames := 0
var _frame_seconds := 0.0
var _season := 1
var _clock := -1  # stays at this one, or -1 while days go by
var _weather := 0
var _has_people := true
var _keys := {}
var _is_driven := false  # by --shots or --times


func _init() -> void:
	_model.apply("welcome", {"world_id": "show", "time_text": "", "speed": SPEED}, 0)
	# The game has one forest, and here there are more like it.
	var known: Dictionary = _view._library._known["medieval"]
	for i in WOODS:
		known["wood_%d" % i] = known["forest_1"]
	_model.apply("world_static", _island(), 0)
	_model.apply("ground", _ground(), 0)
	_send()
	root.add_child(_view)
	var layer := CanvasLayer.new()
	_title.position = Vector2(20, 12)
	_title.add_theme_font_size_override("font_size", 22)
	_title.add_theme_color_override("font_outline_color", Color.BLACK)
	_title.add_theme_constant_override("outline_size", 6)
	layer.add_child(_title)
	root.add_child(layer)
	var arguments := OS.get_cmdline_user_args()
	if "--half-new" in arguments:
		_build_new()
	_is_driven = "--shots" in arguments or "--times" in arguments
	if "--shots" in arguments:
		var at := arguments.find("--shots")
		_take_shots(arguments[at + 1], arguments.slice(at + 2))
	elif "--times" in arguments:
		_measure()


func _process(delta: float) -> bool:
	_frames += 1
	_frame_seconds += delta
	_model.advance(delta)
	if _is_driven:
		return false
	_seconds += delta
	_until_snapshot -= delta
	if _was_pressed(KEY_S):
		_season += 1
	if _was_pressed(KEY_T):
		_clock = (_clock + 1) % CLOCKS.size()
	if _was_pressed(KEY_W):
		_weather += 1
	if _was_pressed(KEY_P):
		_has_people = not _has_people
	if _was_pressed(KEY_G):
		_view._plants.visible = not _view._plants.visible
	if _seconds >= DAY_SECONDS:
		_seconds = 0.0
		_season += int(_clock < 0)
	if _until_snapshot <= 0.0:
		_until_snapshot = SNAPSHOT_SECONDS
		_send()
		_title.text = (
			"%s, %s, %.2f ms a frame"
			% [_model.time_text, _model.weather["kind"], _frame_seconds * 1000.0 / _frames]
		)
		_frames = 0
		_frame_seconds = 0.0
	return false


## The view builds in the era it's told, so the old homes are there first, and then the new ones.
func _build_new() -> void:
	while _view.place_shapes.is_empty():
		await process_frame
	_model.era = "renaissance"
	_model.places = _model.places.duplicate(true)
	for place: Dictionary in _model.places:
		if place.get("building") == "house" and place["look"] in REBUILT + NEW.keys():
			place["building"] = NEW.get(place["look"], "house")
			place["rebuilt"] = true
	_model.static_version += 1


func _was_pressed(key: Key) -> bool:
	var is_down := Input.is_physical_key_pressed(key)
	var is_new: bool = is_down and not _keys.get(key, false)
	_keys[key] = is_down
	return is_new


func _show(look: Array) -> void:
	_season = SEASONS.find(look[0])
	_weather = WEATHERS.find(look[2])
	_send(look[1])
	await process_frame
	_view._daylight.skip()
	_view._plants.finish()
	if look[3] == OPENING:
		root.get_camera_3d().transform = _view.viewpoint.village()
	elif look[3] == YARDS:
		_look_at_a_yard()
	else:
		root.get_camera_3d().look_at_from_position(look[3][0], look[3][1])
	for i in 150:  # somebody walks by, and birds and butterflies need a while to come
		var step := Vector3(i * 0.04, 0.0, 12.0 + sin(i * 0.05))
		step.y = _model.hills.height_at(step.x, step.z)
		_view._alive.puddles = _view._daylight.puddles
		_view._alive.go(0.1, _model, _view._daylight.look, {"walker": step}, {})
	if look[3] == HILL:
		_raise(Vector2(27.0, 27.0), 8.0, 3.0)
	if look[3] == BIRDS:  # wherever they are
		var bird: Vector3 = _view._alive.flocks[0].birds[0].at
		root.get_camera_3d().look_at_from_position(bird + Vector3(1.6, 1.1, 2.4), bird)
	elif look[3] == JETTY:
		var jetty: Vector3 = _view.place_shapes["fishing_spot"].position
		var out := Vector3(jetty.x, 0.0, jetty.z).normalized()
		var from := jetty + out * 4.5 + out.cross(Vector3.UP) * 3.5 + Vector3.UP * 2.4
		root.get_camera_3d().look_at_from_position(from, jetty + out * 1.2)
	elif look[3] in [BUTTERFLIES, FIREFLIES]:
		var places: Array = _view._alive._places
		var one: Vector3 = places[0][0][0] if look[3] == BUTTERFLIES else places[1][0][0]
		var at := one + Vector3.UP * 0.4
		root.get_camera_3d().look_at_from_position(at + Vector3(1.0, 0.7, 2.6), at)


## A hill, as when the god raises the land there. It's there at once.
func _raise(middle: Vector2, reach: float, high: float) -> void:
	var changed := []
	for i in GRID * GRID:
		var at := (Vector2(i % GRID, i / GRID) - Vector2.ONE * (GRID - 1) / 2.0) * CELL
		var share := 1.0 - smoothstep(0.0, reach, at.distance_to(middle))
		if share > 0.0:
			var now := _model.hills.height_at(at.x, at.y)
			changed.append([i, roundi((now + share * high) * 100.0), 0, false])
	_model.apply("ground", {"changed": changed}, _model.tick)
	_model.hills.go(INF)
	_view._follow_land()


func _look_at_a_yard() -> void:
	_view._camera.was_moved = true  # or it flees from a tree close by
	_view._process(0.0)
	var fullest: Node3D
	var most := -1
	for shape: Node3D in _view.place_shapes.values():
		var yard := shape.get_node_or_null("Yard")
		if yard == null:
			continue
		var plots: Dictionary = yard.get_meta("plots")
		if plots.size() * 10 + yard.get_child_count() > most:
			fullest = shape
			most = plots.size() * 10 + yard.get_child_count()
	var from := fullest.transform * Vector3(7.5, 5.5, -13.0)
	root.get_camera_3d().look_at_from_position(from, fullest.position + Vector3.UP)


func _take_shots(folder: String, wanted: Array) -> void:
	await process_frame
	for name: String in LOOKS:
		if wanted.is_empty() or name in wanted:
			await _show(LOOKS[name])
			for i in 4:
				await process_frame
			root.get_texture().get_image().save_png(folder.path_join("%s.png" % name))
			print("saved ", name)
	quit()


func _measure() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await process_frame
	await create_timer(SETTLE_SECONDS).timeout
	print("%s, %d things to draw" % [root.get_visible_rect().size, _count_meshes()])
	for case: Array in TIMES:
		_has_people = case[2]
		_view._plants.visible = case[3]
		await _show(LOOKS[case[1]])
		await create_timer(SETTLE_SECONDS).timeout
		var began := Time.get_ticks_usec()
		var before := began
		var worst := 0
		var frames := 0
		while Time.get_ticks_usec() - began < MEASURE_SECONDS * 1e6:
			await process_frame
			var now := Time.get_ticks_usec()
			worst = maxi(worst, now - before)
			before = now
			frames += 1
		var average := (Time.get_ticks_usec() - began) / 1000.0 / frames
		print("%s: %.2f ms a frame, the worst one %.1f" % [case[0], average, worst / 1000.0])
	quit()


func _count_meshes() -> int:
	return root.find_children("*", "GeometryInstance3D", true, false).size()


## The places the world starts with, houses in rings round the well, and small woods.
func _island() -> Dictionary:
	var places := []
	for id: String in ["well", "food_store", "fishing_spot", "shell_beach", "quarry_1"]:
		places.append(_known(Content.load_object("places", id)))
	for i in HOUSES:
		var ring := 0 if i < 7 else 1 if i < 17 else 2
		var spot := Vector2.from_angle(TAU * i / [7, 10, 13][ring] + ring * 0.3)
		spot *= [13.0, 24.0, 36.0][ring]
		places.append(_built("house", i, spot))
	for i in 3:
		places.append(_built("field", i, Vector2.from_angle(1.0 + i * 2.1) * 46.0))
	for i in WOODS:
		var wood := _known(Content.load_object("places", "forest_1"))
		var spot := Vector2.from_angle(0.5 + i * TAU / WOODS) * 49.0
		wood.merge({"x": spot.x, "z": spot.y}, true)
		places.append(wood.merged({"id": "wood_%d" % i}, true))
	return {"island_radius": 60.0, "places": places, "villagers": range(PEOPLE).map(_introduced)}


func _introduced(i: int) -> Dictionary:
	return {
		"id": "p%d" % i,
		"name": "Villager %d" % i,
		"family": "f%d" % (i % 5),
		"looks": {"skin": i % 5 + 1, "hair": i % 4 + 1, "body": BODIES[i % BODIES.size()]},
	}


func _known(place: Dictionary) -> Dictionary:
	var known := {}
	for field: String in ["id", "label", "x", "z", "radius", "provides"]:
		known[field] = place[field]
	return known


func _built(kind: String, i: int, spot: Vector2) -> Dictionary:
	var size: Dictionary = Content.load_object("buildings", kind)["footprint"]
	return {
		"id": "%s_%d" % [kind, i],
		"label": kind,
		"x": spot.x,
		"z": spot.y,
		"radius": Vector2(size["w"], size["d"]).length() / 2.0,
		"provides": [],
		"building": kind,
		"look": i,
		"w": size["w"],
		"d": size["d"],
	}


## Soft hills, and paths from every house to the well.
func _ground() -> Dictionary:
	var heights := []
	var trodden := []
	for i in GRID * GRID:
		var at := (Vector2(i % GRID + 0.5, i / GRID + 0.5) - Vector2(GRID, GRID) / 2.0) * CELL
		var inland := clampf((60.0 - at.length()) / 8.0, 0.0, 1.0)
		var up := (sin(at.x / 13.0) + cos(at.y / 15.0) + 2.0) * 45.0
		up *= smoothstep(9.0, 26.0, at.length())
		heights.append(-100 if at.length() >= 60.0 else roundi(up * inland))
		var worn := 230.0 * (1.0 - smoothstep(2.0, 6.0, at.length()))
		for place: Dictionary in _model.places:
			if place.get("building") == "house":
				var home := Vector2(place["x"], place["z"])
				home -= home.normalized() * 4.0  # to the door
				var near := Geometry2D.get_closest_point_to_segment(at, Vector2.ZERO, home)
				worn = maxf(worn, 190.0 * (1.0 - smoothstep(0.4, 1.9, at.distance_to(near))))
		trodden.append(roundi(worn))
	return {"size": GRID, "cell": CELL, "heights": heights, "trodden": trodden, "water": []}


func _send(minute := -1) -> void:
	_tick += 1
	if minute < 0:
		minute = CLOCKS[_clock] if _clock >= 0 else int(_seconds / DAY_SECONDS * 1440.0)
	var season: String = SEASONS[_season % 4]
	var body := {
		"time_text": "%s day 5, year 1, %02d:%02d" % [season, minute / 60, minute % 60],
		"minute_of_day": minute,
		"speed": SPEED,
		"weather": {"kind": WEATHERS[_weather % WEATHERS.size()], "temperature": 10},
		"villagers": range(PEOPLE if _has_people else 0).map(_villager),
		"houses": range(HOUSES).map(_home.bind(minute)),
		"fields": range(3).map(_field),
	}
	_model.apply("snapshot", body, _tick)


func _field(i: int) -> Dictionary:
	return {"place": "field_%d" % i, "state": ["planted", "growing", "ripe"][i]}


func _villager(i: int) -> Dictionary:
	var way := TAU * i / PEOPLE + (_tick * 0.05 if i % 2 == 0 else 0.0)
	var spot := Vector2.from_angle(way) * (4.5 + (i % 6) * 2.4)
	return {
		"id": "p%d" % i,
		"x": spot.x,
		"z": spot.y,
		"place": null,
		"activity": "",
		"needs": {},
		"doing": "walk" if i % 2 == 0 else ["talk", "think", "play", "celebrate"][i / 2 % 4],
		"trade": TRADES[i % TRADES.size()],
	}


func _home(i: int, minute: int) -> Dictionary:
	var is_dark := minute > 1140 or minute < 420
	return {
		"place": "house_%d" % i,
		"beds": 4,
		"residents": [] if i % 9 == 8 else ["p%d" % i, "p%d" % ((i + 7) % PEOPLE)],
		"hearth": i % 3 != 0,
		"lamp": is_dark and (i % 4 != 0 or i in NEW),
	}
