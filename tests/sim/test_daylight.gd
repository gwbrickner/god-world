extends GutTest
## The light, the seasons and the hours in the PC app (#384).

const Daylight := preload("res://client/daylight.gd")
const IslandView := preload("res://client/island_view.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const ViewModel := preload("res://client/view_model.gd")

const SPEED := {"mode": "normal", "until_tick": null, "until_text": null}

var _model: ViewModel
var _view: IslandView
var _tick := 0


func before_each() -> void:
	_tick = 0
	_model = ViewModel.new()
	_view = add_child_autofree(IslandView.new(_model))
	_view.set_process(false)
	_view._daylight.set_process(false)


func _at(date: String, clock: String, more := {}) -> Dictionary:
	_tick += 1
	var minute := clock.get_slice(":", 0).to_int() * 60 + clock.get_slice(":", 1).to_int()
	var body := {"time_text": "%s, %s" % [date, clock], "speed": SPEED, "villagers": []}
	body.merge({"minute_of_day": minute})
	_model.apply("snapshot", body.merged(more, true), _tick)
	_model.advance(5.0)
	return _view._daylight.wanted()


func test_a_day_goes_from_night_to_night() -> void:
	var date := "summer day 5, year 1"
	assert_almost_eq(_at(date, "02:00")["lamps"], 1.0, 0.001)
	assert_almost_eq(_at(date, "12:00")["lamps"], 0.0, 0.001)
	assert_almost_eq(_at(date, "21:30")["lamps"], 1.0, 0.001, "when the sim lights the lamps")
	assert_gt(_at(date, "19:36")["sky_tint"], 0.8, "dusk")
	var before := _at(date, "00:00")
	for minute in range(1, 1440):
		var now := _at(date, "%02d:%02d" % [minute / 60, minute % 60])
		for key: String in ["sun", "shade", "lamps", "stars", "sun_height"]:
			var most := 1.0 if key == "sun_height" else 0.03
			assert_lt(absf(now[key] - before[key]), most, "%s at %d" % [key, minute])
		before = now
	assert_gt(_at(date, "07:00")["sun_turn"], _at(date, "18:00")["sun_turn"], "it goes round")


func test_seasons_turn_into_each_other_over_two_days() -> void:
	var snow := func(date: String, clock: String) -> float: return _at(date, clock)["snow"]
	assert_eq(snow.call("autumn day 9, year 1", "23:59"), 0.0)
	var on_the_way: Array = [
		snow.call("autumn day 10, year 1", "12:00"),
		snow.call("autumn day 10, year 1", "23:59"),
		snow.call("winter day 1, year 1", "00:01"),
		snow.call("winter day 1, year 1", "12:00"),
	]
	for i in 4:
		assert_almost_eq(on_the_way[i], [0.25, 0.5, 0.5, 0.75][i], 0.01)
	assert_almost_eq(snow.call("winter day 2, year 1", "00:01"), 1.0, 0.001)
	assert_eq(snow.call("spring day 1, year 1", "06:00"), 0.0, "no winter before the world")
	assert_gt(snow.call("spring day 1, year 2", "06:00"), 0.0)


func test_the_weather_is_the_sims() -> void:
	var date := "summer day 5, year 1"
	var clear := _at(date, "12:00")
	var rain := _at(date, "12:00", {"weather": {"kind": "rain", "temperature": 12}})
	assert_gt(rain["wet"] if "wet" in rain else rain["rain"], 0.0)
	assert_lt(rain["sun"], clear["sun"])
	var cloudy := _at(date, "12:00", {"weather": {"kind": "cloudy", "temperature": 12}})
	assert_eq(cloudy["rain"], 0.0)
	assert_between(cloudy["overcast"], 0.1, 0.6)
	var snow := _at(
		"winter day 5, year 1", "12:00", {"weather": {"kind": "snow", "temperature": -3}}
	)
	assert_gt(snow["snowfall"], 0.3)
	assert_eq(snow["rain"], 0.0)
	assert_eq(_at("winter day 5, year 1", "12:00")["snowfall"], 0.0, "a clear winter day")
	assert_eq(_at(date, "12:00", {"weather": {"kind": "frogs", "temperature": 9}}), clear)


func test_nothing_jumps() -> void:
	_at("summer day 5, year 1", "12:00")
	_view._daylight.skip()
	assert_eq(_view._daylight.look["lamps"], 0.0)
	_at("summer day 5, year 1", "23:00", {"weather": {"kind": "storm", "temperature": 9}})
	var before := 0.0
	for i in 40:
		_view._daylight._process(0.1)
		assert_lt(_view._daylight.look["lamps"] - before, 0.08)
		before = _view._daylight.look["lamps"]
	assert_gt(before, 0.8)


func test_days_that_flash_by_stay_noon() -> void:
	var noon := _at("summer day 5, year 1", "12:00")
	for i in 6:
		_tick += 50
		var body := {"time_text": "summer day 5, year 1, 23:00", "speed": SPEED, "villagers": []}
		_model.apply("snapshot", body, _tick)
		_model.advance(0.25)
	assert_eq(_view._daylight.wanted(), noon)


func test_an_older_sim_has_the_clock_in_its_text_only() -> void:
	_model.apply(
		"snapshot", {"time_text": "winter day 5, year 1, 23:00", "speed": SPEED, "villagers": []}, 1
	)
	assert_eq(_view._daylight.wanted()["snow"], 1.0)
	assert_almost_eq(_view._daylight.wanted()["lamps"], 1.0, 0.001)
	_model.time_text = "nobody knows"
	assert_eq(_view._daylight.wanted()["lamps"], 0.0, "noon")


func test_lamps_are_as_bright_as_it_is_dark() -> void:
	var house := {"id": "h", "label": "", "x": 20, "z": 0, "radius": 4, "provides": ["sleep"]}
	_model.apply("world_static", {"island_radius": 60.0, "places": [house], "villagers": []}, 0)
	var homes := {"houses": [{"place": "h", "beds": 4, "residents": [], "lamp": true}]}
	_at("summer day 5, year 1", "12:00", homes)
	_view._daylight.skip()
	_view._process(0.1)
	var home := _view.place_shapes["h"] as PlacedModel
	home._fade.custom_step(PlacedModel.LAMP_FADES)  # it goes on slowly
	var lamp: OmniLight3D = home._lamps[0]
	assert_eq(lamp.light_energy, 0.0, "at noon")
	_at("summer day 5, year 1", "22:00", homes)
	_view._daylight.skip()
	assert_almost_eq(lamp.light_energy, 1.5, 0.001)


func test_paths_and_walls_mark_the_ground() -> void:
	var house := {"id": "h", "label": "", "x": 20, "z": 0, "radius": 4, "provides": ["sleep"]}
	_model.apply("world_static", {"island_radius": 60.0, "places": [house], "villagers": []}, 0)
	var trodden := []
	trodden.resize(3600)
	trodden.fill(0)
	trodden[30 * 60 + 10] = 255  # at -39, 1
	var ground := {"size": 60, "cell": 2.0, "heights": trodden, "trodden": trodden, "water": []}
	_model.apply("ground", ground, 0)
	_at("summer day 5, year 1", "12:00")
	_view._process(0.1)
	var marks := _model.worn.texture().get_image()
	var at := func(x: float, z: float) -> Color:
		return marks.get_pixel(int(x * 2.0 + 120.0), int(z * 2.0 + 120.0))
	assert_gt(at.call(-39.0, 1.0).r, 0.6, "a path")
	assert_eq(at.call(-20.0, 1.0).r, 0.0)
	assert_gt(at.call(20.0, 3.0).g, 0.3, "the shade of a wall")
	assert_eq(at.call(20.0, 9.0).g, 0.0)
	assert_gt(_model.worn.worn_at(-39.0, 1.0), 0.8)
	_model.apply("ground", {"changed": [[30 * 60 + 10, 255, 0, false]]}, 1)
	assert_eq(_model.worn.worn_at(-39.0, 1.0), 0.0, "it grows over")


func test_two_snapshots_at_once_are_not_fast_speed() -> void:
	var night := {"time_text": "summer day 5, year 1, 23:00", "speed": SPEED, "villagers": []}
	for tick in 5:
		_model.apply("snapshot", night, tick)
		if tick != 2:
			_model.advance(1.0)
	assert_lt(_model.minutes_per_second(), 3.0)
	assert_eq(_view._daylight.wanted()["lamps"], 1.0, "still night")


## The sky lights the shade, and with light from the sky Godot doesn't look at
## `ambient_light_energy`: for months the number did nothing, and everything looked flat.
func test_shade_gets_darker_with_its_number() -> void:
	var date := "summer day 5, year 1"
	_at(date, "12:00")
	_view._daylight.skip()
	var mood: Node = _view._daylight._mood
	var environment: Environment = (
		mood.find_children("*", "WorldEnvironment", false, false)[0].environment
	)
	var sky := environment.sky.sky_material as ShaderMaterial
	assert_eq(environment.ambient_light_source, Environment.AMBIENT_SOURCE_SKY)
	var look: Dictionary = _view._daylight.look.duplicate()
	for number: float in [0.6, 0.35, 0.1]:
		look["shade"] = number
		mood.show_only(look)
		assert_almost_eq(float(sky.get_shader_parameter("shade_strength")), number, 0.001)
	# What the shade gets is what the sky is in this pass, so the number has to be in there.
	var lit := sky.shader.code.get_slice("AT_CUBEMAP_PASS", 1)
	assert_string_contains(lit.get_slice("}", 0), "COLOR *= shade_strength")


func test_shade_is_darker_than_sun_at_every_hour_but_never_black() -> void:
	var date := "summer day 5, year 1"
	for hour in 24:
		var now := _at(date, "%02d:00" % hour)
		assert_lt(now["shade"], now["sun"] * 0.85, "%d:00" % hour)
		assert_gt(now["shade"], 0.12, "%d:00" % hour)
	var clear: float = _at(date, "12:00")["shade"]
	var rain: float = _at(date, "12:00", {"weather": {"kind": "rain", "temperature": 12}})["shade"]
	assert_gt(rain, clear * 0.9, "a rainy day is grey, not gloomy")
