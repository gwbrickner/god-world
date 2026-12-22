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


func test_the_sea_has_the_shape_of_the_coast() -> void:
	_snapshot()
	var paint := _view._library.materials().water()
	assert_eq(_view._sea.material_override, paint)
	assert_eq(paint.get_shader_parameter("height_points"), 1.0, "flat, with only sea around it")
	_hills()
	assert_eq(paint.get_shader_parameter("height_points"), _model.hills.picture().get_width())
	assert_eq(paint.get_shader_parameter("height_area"), _model.hills.reach())
	assert_eq(paint.get_shader_parameter("map_ends"), 60.0)
	assert_gt(_view._sea.position.y + _view._sea.DEPTH / 2.0, Hills.SEA_LEVEL)


func test_the_light_on_the_water_lies_toward_the_sun() -> void:
	_snapshot()
	var paint := _view._library.materials().water()
	var toward: Vector3 = paint.get_shader_parameter("to_sun")
	assert_almost_eq(toward, _view._daylight.sun().basis.z, Vector3.ONE * 0.001)
	assert_gt(toward.y, 0.0)


func test_weaker_cards_get_less_of_it() -> void:
	var materials := _view._library.materials()
	assert_eq(materials.water().get_shader_parameter("lively"), 1.0)
	_view.thin_effects(Graphics.EFFECTS[Graphics.LIGHT])
	assert_eq(materials.water().get_shader_parameter("lively"), 0.5)


## Lets it go on for so many seconds, with somebody at each of these spots.
func _live(seconds: float, people := []) -> void:
	for i in int(seconds / 0.1):
		var season: String = _model.date()["season"]
		var camera := Vector3(0.0, 3.0, 0.0)
		_view._life.go(0.1, _view._daylight.look, season, camera, people)


func _meadow(more := {}) -> void:
	_hills()
	_snapshot(more)
	_view._plants.finish()


func test_birds_land_and_fly_up_when_somebody_comes() -> void:
	_meadow()
	_live(12.0)
	var life := _view._life
	assert_eq(life.count("birds"), life.BIRDS)
	var flock: Object = life._flocks[0]
	var bird: Node3D = flock.birds[0]
	assert_false(bird.is_flying)
	var ground := _model.hills.height_at(bird.position.x, bird.position.z)
	assert_almost_eq(bird.position.y, ground, 0.05, "on the ground")
	var before: Vector2 = flock.at
	flock.leaves_in = 100.0
	flock.has_sat = life.LEAST_STAY
	_live(0.5, [bird.position + Vector3(1.0, 0.0, 0.0)])
	assert_ne(flock.at, before)
	_live(0.6)
	assert_true(bird.is_flying)
	assert_gt(bird.position.y, ground + 0.2)


func test_who_is_out_depends_on_the_hour_and_the_weather() -> void:
	_meadow()
	_live(8.0)
	assert_gt(_view._life.count("butterflies"), 3)
	assert_eq(_view._life.count("fireflies"), 0)
	_snapshot({"time_text": "summer day 5, year 1, 23:30"})
	_live(20.0)
	assert_eq(_view._life.count("butterflies"), 0)
	assert_eq(_view._life.count("birds"), 0)
	assert_gt(_view._life.count("fireflies"), 5)
	_snapshot({"weather": {"kind": "rain", "temperature": 14}})
	_live(20.0)
	for kind: String in ["birds", "butterflies", "fireflies"]:
		assert_eq(_view._life.count(kind), 0, kind)
	_snapshot({"time_text": "winter day 5, year 1, 12:00"})
	_live(8.0)
	assert_eq(_view._life.count("butterflies"), 0)


func test_half_of_the_small_life_on_weaker_cards() -> void:
	_view.thin_effects(Graphics.EFFECTS[Graphics.LIGHT])
	_meadow()
	_live(12.0)
	assert_eq(_view._life.count("birds"), _view._life.BIRDS / 2)
	assert_between(_view._life.count("butterflies"), 1, 5)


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


func test_footprints_in_snow_but_not_in_grass() -> void:
	_hills()
	_snapshot()
	var prints := _view._footprints
	var walk := func(snow: float, puddles: float) -> int:
		var before: int = prints.count()
		for i in 20:
			var at := Vector3(i * 0.2, 0.0, 0.0)
			at.y = _model.hills.height_at(at.x, at.z)
			prints.go(0.1, snow, puddles, Vector3(0.0, 3.0, 0.0), {"mira": at})
		return prints.count() - before
	assert_eq(walk.call(0.0, 0.0), 0)
	assert_eq(walk.call(0.0, 1.0), 0, "it's only wet grass")
	assert_between(walk.call(1.0, 0.0), 8, 11)
	prints.go(0.1, 1.0, 0.0, Vector3.ZERO, {"mira": Vector3(3.8, 9.0, 0.0)})
	prints.go(0.1, 1.0, 0.0, Vector3.ZERO, {})
	assert_true(prints._last.is_empty(), "whoever is gone is forgotten")


func _body(more := {}) -> Dictionary:
	return {"time_text": SUMMER, "speed": SPEED, "villagers": []}.merged(more, true)
