extends GutTest
## What moves by itself in the app: the wind, the sea and small things (#445).

const Graphics := preload("res://client/graphics.gd")
const Hills := preload("res://client/hills.gd")
const IslandView := preload("res://client/island_view.gd")
const ViewModel := preload("res://client/view_model.gd")

const SPEED := {"mode": "normal", "until_tick": null, "until_text": null}
const SUMMER := "summer day 5, year 1, 12:00"
const SHADERS := "res://client/look/shaders/"

var _model: ViewModel
var _view: IslandView


func before_each() -> void:
	_model = ViewModel.new()
	_view = add_child_autofree(IslandView.new(_model))
	_view.set_process(false)
	_view._daylight.set_process(false)
	_model.apply("welcome", {"world_id": "alive", "time_text": SUMMER, "speed": SPEED}, 0)
	_model.apply("world_static", {"island_radius": 60.0, "places": [], "villagers": []}, 0)


func _snapshot(more := {}) -> void:
	var body := {"time_text": SUMMER, "speed": SPEED, "villagers": []}
	_model.apply("snapshot", body.merged(more, true), _model.tick + 1)
	_view._daylight.skip()
	_view._process(0.1)


func _hills() -> void:
	var heights := []
	heights.resize(60 * 60)
	heights.fill(20)
	_model.apply("ground", {"cell": 2.0, "size": 60, "heights": heights, "trodden": []}, 0)
	_view._process(0.1)


func test_there_is_only_one_wind() -> void:
	for file: String in ["painted.gdshaderinc", "carpet.gdshader", "smoke.gdshader"]:
		var code := FileAccess.get_file_as_string(SHADERS + file)
		assert_string_contains(code, '#include "wind.gdshaderinc"')
		assert_string_contains(code, "gust(")
		assert_false("global uniform float wind" in code, "%s has a wind of its own" % file)


func test_the_sea_shines_toward_the_sun() -> void:
	_snapshot()
	var paint: ShaderMaterial = _view._alive.water.sea()
	assert_eq(_view._alive._sea.material_override, paint)
	var toward: Vector3 = paint.get_shader_parameter("to_sun")
	assert_almost_eq(toward, _view._daylight.sun().basis.z, Vector3.ONE * 0.001)
	assert_gt(paint.get_shader_parameter("glitter"), 0.9)
	_snapshot({"time_text": "summer day 5, year 1, 23:30"})
	assert_lt(paint.get_shader_parameter("glitter"), 0.1)


func test_the_foam_follows_the_land() -> void:
	var paint: ShaderMaterial = _view._alive.water.sea()
	_snapshot()
	assert_null(paint.get_shader_parameter("height_area"), "a flat island has no coast")
	_hills()
	assert_eq(paint.get_shader_parameter("height_area"), _model.hills.reach())
	assert_eq(paint.get_shader_parameter("height_points"), _model.hills.picture().get_width())


func test_a_jetty_has_rings() -> void:
	var jetty := {"id": "fishing_spot", "label": "", "x": 0.0, "z": -58.0, "radius": 4}
	jetty = jetty.merged({"provides": ["fish"]})
	var body := {"island_radius": 60.0, "places": [jetty], "villagers": []}
	_model.apply("world_static", body, 0)
	_view._process(0.1)
	assert_eq(_view._alive._rings.size(), 0, "a flat island has no sea around it")
	_hills()
	assert_eq(_view._alive._rings.size(), 1)


func _meadow(more := {}) -> void:
	_hills()
	_snapshot(more)
	_view._plants.finish()


## Lets it go on for so many seconds, with people at these places.
func _live(seconds: float, people := {}) -> void:
	for i in int(seconds / 0.1):
		_view._alive.go(0.1, _model, _view._daylight.look, people, {})
		for flock in _view._alive.flocks:
			flock.step(0.1)


func test_butterflies_are_over_flowers_and_not_too_many() -> void:
	_meadow()
	var places: Array = _view._alive._places
	assert_between(places[0].size(), 4, 12)
	var flowers := []
	for plants: Array in _view._plants._all.values():
		for plant: Object in plants:
			if plant.kind in _view._plants.BLOOMS:
				flowers.append(plant.at)
	for spots: Array in places[0]:
		assert_true(Vector2(spots[0].x, spots[0].z) in flowers)
		for other: Array in places[0]:
			if other != spots:
				assert_gt(spots[0].distance_to(other[0]), 15.9)
	assert_between(places[1].size(), 3, 9)
	assert_between(places[2][0].size(), 3, 5, "fish")
	for at: Vector3 in places[2][0]:
		assert_lt(_model.hills.height_at(at.x, at.z), at.y - 0.8, "also at low tide")
	var nodes := _view._alive._nodes.duplicate()
	_view._alive.settle(_view._plants)
	assert_eq(_view._alive._nodes, nodes, "nothing starts again for no reason")


func test_never_in_fast_speed_or_in_the_rain() -> void:
	_meadow()
	var shares := func() -> Dictionary: return _view._alive.life.shares
	_live(5.0)
	var day := {"butterflies": 1.0, "bees": 0.0, "birds": 1.0, "fish": 0.0, "fireflies": 0.0}
	assert_eq(shares.call(), day)
	_snapshot({"speed": {"mode": "fast", "until_tick": null, "until_text": null}})
	_live(5.0)
	assert_eq(shares.call().values().max(), 0.0)
	_snapshot({"weather": {"kind": "rain", "temperature": 14}})
	_live(5.0)
	assert_eq(shares.call().values().max(), 0.0)
	_snapshot({"time_text": "summer day 5, year 1, 23:30"})
	_live(5.0)
	var night := {"butterflies": 0.0, "bees": 0.0, "birds": 0.0, "fish": 0.0, "fireflies": 1.0}
	assert_eq(shares.call(), night)
	_snapshot({"weather": {"kind": "drought", "temperature": 30}})
	_live(5.0)
	assert_eq(shares.call()["butterflies"], 1.0, "a drought is a clear sky")


func test_birds_sit_on_paths_and_move_when_something_is_built_there() -> void:
	_meadow()
	var trodden: Array[Rect2] = []
	for i in 12:
		trodden.append(Rect2(i * 3.0 - 18.0, 4.0, 2.0, 2.0))
	_view._alive.set_ground("alive", trodden, [])
	assert_eq(_view._alive.flocks.size(), 2)
	var flock: Object = _view._alive.flocks[0]
	for at: Vector3 in flock.places:
		assert_almost_eq(at.z, 5.0, 0.01)
	_view._alive.set_ground("alive", trodden.slice(1), [])
	assert_eq(_view._alive.flocks[0], flock, "another path is no reason to go")
	var first: Vector3 = flock.places[0]
	var house: Array[Rect2] = [Rect2(first.x - 2.0, first.z - 2.0, 4.0, 4.0)]
	_view._alive.set_ground("alive", trodden, house)
	for other in _view._alive.flocks:
		assert_true(_view._alive._fits(other.places))


func test_half_of_it_on_weaker_cards() -> void:
	_view.thin_effects(Graphics.EFFECTS[Graphics.LIGHT])
	_meadow()
	assert_lt(_view._alive._places[0].size(), 7)
	assert_between(_view._alive._places[1].size(), 1, 5)
	assert_eq(_view._alive.water.sea().get_shader_parameter("glitter"), 0.5)


func test_rain_leaves_puddles_that_dry_up() -> void:
	_snapshot()
	var daylight := _view._daylight
	assert_eq(daylight.puddles, 0.0)
	var rain := {"weather": {"kind": "rain", "temperature": 14}}
	for i in 45:
		_model.apply("snapshot", _body(rain), _model.tick + 1)
		daylight._process(0.0)
	assert_almost_eq(daylight.puddles, 1.0, 0.03)
	_model.apply("snapshot", _body(), _model.tick + 1)
	daylight._process(0.0)
	assert_gt(daylight.puddles, 0.9, "still there after the rain")
	var ground := _view._library.materials().ground()
	assert_eq(ground.get_shader_parameter("puddles"), daylight.puddles)
	_model.apply("snapshot", _body(), _model.tick + 420)
	daylight._process(0.0)
	assert_eq(daylight.puddles, 0.0)


func test_a_drought_turns_the_grass_and_rain_ends_it() -> void:
	_snapshot({"weather": {"kind": "drought", "temperature": 30}})
	assert_eq(_view._daylight.parched, 1.0, "it's been dry for long when the app starts")
	var carpet := _view._library.materials().carpet()
	assert_eq(carpet.get_shader_parameter("parched"), 1.0)
	_model.apply("snapshot", _body(), _model.tick + 480)
	_view._daylight._process(0.0)
	assert_almost_eq(_view._daylight.parched, 0.5, 0.01)


func test_the_shadows_of_clouds_need_a_sun() -> void:
	assert_true(ProjectSettings.has_setting("shader_globals/cloud_shade"))
	for file: String in ["painted.gdshaderinc", "carpet.gdshader", "island.gdshader"]:
		assert_string_contains(FileAccess.get_file_as_string(SHADERS + file), "clouded(")


func test_footprints_in_snow_and_mud_but_not_in_grass() -> void:
	_meadow()
	var prints: Object = _view._alive.prints
	var walk := func() -> int:
		var before: int = prints._next
		for i in 20:
			var at := Vector3(i * 0.2, 0.0, 0.0)
			at.y = _model.hills.height_at(at.x, at.z)
			_live(0.1, {"mira": at})
		return prints._next - before
	assert_eq(walk.call(), 0)
	_view._alive.puddles = 1.0
	assert_eq(walk.call(), 0, "it's only wet grass")
	_view._alive.puddles = 0.0
	_snapshot({"time_text": "winter day 5, year 1, 12:00"})
	assert_between(walk.call(), 8, 20)
	_snapshot(
		{
			"time_text": "winter day 5, year 1, 12:00",
			"speed": {"mode": "fast", "until_tick": null, "until_text": null}
		}
	)
	assert_eq(walk.call(), 0, "not in fast speed")
	assert_true(_view._alive._known.is_empty())


func test_prints_end_where_a_puddle_begins() -> void:
	var code := FileAccess.get_file_as_string(SHADERS + "footprint.gdshader")
	assert_string_contains(code, "in_puddle(")
	_view._alive.puddles = 0.7
	_meadow()
	_live(0.1)
	var level: float = _view._alive.prints._paint.get_shader_parameter("puddles")
	assert_almost_eq(level, _view._alive.puddles, 0.001)


func _body(more := {}) -> Dictionary:
	return {"time_text": SUMMER, "speed": SPEED, "villagers": []}.merged(more, true)


func _raise(cells: Array, height: int) -> void:
	var changed := cells.map(func(cell: int) -> Array: return [cell, height, 0, false])
	_model.apply("ground", {"changed": changed}, _model.tick)


func test_a_hill_grows_without_making_anything_anew() -> void:
	var house := {"id": "home", "label": "", "x": 1.0, "z": 1.0, "radius": 4, "building": "house"}
	house = house.merged({"provides": ["sleep"], "w": 6, "d": 5})
	var body := {"island_radius": 60.0, "places": [house], "villagers": []}
	_model.apply("world_static", body, 0)
	_meadow({"gifts": [{"id": "g", "x": 2.0, "z": 2.0, "item": "wood", "count": 3}]})
	_view._process(0.1)  # the trees that have grown mark the ground
	var ground: Node = _view._ground
	var squares := _view._plants._drawn.duplicate(true)
	var land: ImageTexture = _view._land
	var paths: int = _model.worn.version
	var before: float = _view.place_shapes["home"].position.y
	_raise([1829, 1830, 1831, 1889, 1890, 1891], 120)
	for i in 30:
		_view._process(0.1)
		if i == 24:
			var half: float = _view.place_shapes["home"].position.y
			assert_between(half, before + 0.3, before + 0.7, "on its way")
	for i in 40:
		_view._process(0.1)
	assert_almost_eq(_view.place_shapes["home"].position.y, 1.2, 0.02)
	assert_almost_eq(_view.gifts.shapes["g"].position.y, 1.2, 0.05)
	assert_eq(_view._ground, ground)
	assert_eq(_model.worn.version, paths, "nobody has walked there")
	assert_eq(_view._land, land, "the same picture, with other heights")
	_view._plants.finish()
	assert_eq(_view._plants._drawn, squares, "plants go along in their shader")


func test_plants_go_where_the_land_sinks_under_the_sea() -> void:
	_meadow()
	var at := Vector2(45.0, 1.0)  # near the shore, in the middle of cell 1852
	assert_false(_view._plants._is_low(at))
	_raise([1851, 1852, 1853, 1791, 1792, 1793, 1911, 1912, 1913], -200)
	for i in 70:
		_view._process(0.1)
	_view._plants.finish()
	assert_true(_view._plants._is_low(at))
	for plants: Array in _view._plants._kept.values():
		for plant: Object in plants:
			assert_gt(plant.at.distance_to(at), 1.0)


func test_a_hill_is_there_at_once_in_fast_speed() -> void:
	_meadow({"speed": {"mode": "fast", "until_tick": null, "until_text": null}})
	_raise([1830], 150)
	assert_almost_eq(_model.hills.height_at(1.0, 1.0), 1.5, 0.001)


func test_only_a_new_forest_shoots_up() -> void:
	var there := func(places: Array) -> void:
		var body := {"island_radius": 60.0, "places": places, "villagers": []}
		_model.apply("world_static", body, _model.tick)
		_snapshot()
	there.call([_forest("forest_1", 20.0)])
	assert_eq(_view._growing(), 0, "it was there before")
	there.call([_forest("forest_1", 20.0), _forest("forest_2", -20.0)])
	assert_eq(_view._growing(), 1)


func _forest(id: String, x: float) -> Dictionary:
	return {"id": id, "label": "", "x": x, "z": 0.0, "radius": 6, "provides": []}
