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
