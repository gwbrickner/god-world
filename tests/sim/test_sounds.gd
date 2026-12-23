extends GutTest
## What plays where and when (#529). Nobody here can hear it.

const IslandView := preload("res://client/island_view.gd")
const Person := preload("res://client/person.gd")
const Sounds := preload("res://client/sounds.gd")
const ViewModel := preload("res://client/view_model.gd")

const NORMAL := {"mode": "normal", "until_tick": null, "until_text": null}
const FAST := {"mode": "fast", "until_tick": null, "until_text": null}
const NOON := "summer day 5, year 1, 12:00"

var _model: ViewModel
var _view: IslandView
var _sounds: Sounds


func before_each() -> void:
	_model = ViewModel.new()
	_view = add_child_autofree(IslandView.new(_model))
	_view.set_process(false)
	_view._daylight.set_process(false)
	_sounds = _view._sounds
	_model.apply("welcome", {"world_id": "sounds", "time_text": NOON, "speed": NORMAL}, 0)
	var mira := {"id": "mira", "name": "Mira Holt", "family": "holt"}
	var body := {"island_radius": 60.0, "places": [], "villagers": [mira]}
	_model.apply("world_static", body, 0)


func _snapshot(doing: String, more := {}) -> void:
	var mira := {"id": "mira", "x": 2.0, "z": 3.0, "activity": "", "needs": {}, "doing": doing}
	var body := {"time_text": NOON, "speed": NORMAL, "villagers": [mira]}
	_model.apply("snapshot", body.merged(more, true), _model.tick + 1)
	_view._daylight.skip()
	_view._process(0.05)


## What's playing on a bus.
func _playing(bus: String) -> Array:
	return _sounds._voices.filter(
		func(voice: AudioStreamPlayer3D) -> bool: return voice.playing and voice.bus == bus
	)


func _go(seconds: float) -> int:
	var blows := 0
	for i in int(seconds / 0.05):
		blows += _sounds._blows(_view._camera.position, _view.bodies).size()
		_view._crowd.draw(0.05, _view._camera, {}, [])
	return blows


func test_every_sound_is_there_and_loops_go_on() -> void:
	for file: String in ["wind", "waves", "rain", "leaves"]:
		var loop := load("res://sounds/%s.wav" % file) as AudioStreamWAV
		assert_eq(loop.loop_mode, AudioStreamWAV.LOOP_FORWARD, file)
	var others := ["bird", "thunder_near", "thunder_far", "cricket", "spade", "anvil", "gull"]
	for sound: String in others + Sounds.BLOWS.values():
		for i in Sounds.VERSIONS:
			assert_not_null(_sounds._stream("%s_%d" % [sound, i + 1]), sound)


func test_an_axe_sounds_just_when_it_strikes() -> void:
	_snapshot("chop")
	_view._camera.position = Vector3(2.0, 3.0, 12.0)
	var person := _view.bodies["mira"] as Person
	assert_eq(Sounds.blow_times(person.move_data("chop")).size(), 1)
	assert_eq(Sounds.blow_times(person.move_data("build")).size(), 3)
	var seconds: float = person.move_data("chop")["seconds"]
	assert_between(_go(seconds * 4.0), 3, 5, "once in each swing")
	_view._camera.position.y = 80.0
	assert_eq(_go(seconds * 3.0), 0, "nobody hears it from up there")
	_snapshot("sit")
	_view._camera.position.y = 3.0
	assert_eq(_go(3.0), 0)


func test_it_comes_from_where_they_work() -> void:
	_sounds._say("axe", Vector3(2.0, 1.0, 3.0), Sounds.VILLAGE, Sounds.HEARS)
	assert_eq(_playing(Sounds.VILLAGE).size(), 1)
	assert_eq(_playing(Sounds.VILLAGE)[0].position, Vector3(2.0, 1.0, 3.0))


func test_never_a_wall_of_noise_and_never_twice_the_same() -> void:
	for i in 30:
		_sounds._say("hammer", Vector3.ZERO, Sounds.VILLAGE, Sounds.HEARS)
	assert_eq(_playing(Sounds.VILLAGE).size(), Sounds.VOICES)
	var last := 0
	for i in 40:
		var version := _sounds._version_of("hammer")
		assert_ne(version, last)
		assert_between(version, 1, Sounds.VERSIONS)
		last = version


func test_the_sea_is_loud_at_the_shore_and_the_wind_in_a_storm() -> void:
	var shore := Sounds.sea_at(1.0, 2.0, 0.25)
	assert_gt(shore, Sounds.sea_at(25.0, 2.0, 0.25))
	assert_eq(Sounds.sea_at(60.0, 2.0, 0.25), Sounds.SILENT, "in the middle of the island")
	assert_gt(Sounds.sea_at(60.0, 45.0, 0.25), -25.0, "softly from high up")
	assert_gt(Sounds.wind_at(1.0, 2.0), Sounds.wind_at(0.25, 2.0) + 5.0)
	assert_eq(Sounds.wind_at(0.0, 2.0), Sounds.SILENT, "switched off in effects.json")


func test_birds_sing_by_day_and_only_near_trees() -> void:
	_snapshot("sit")
	_sounds._sing(_model, Vector3.ZERO, [Vector2(80.0, 0.0)])
	assert_eq(_playing(Sounds.NATURE).size(), 0, "too far")
	_sounds._sing(_model, Vector3.ZERO, [Vector2(8.0, 0.0)])
	assert_eq(_playing(Sounds.NATURE).size(), 1)
	_playing(Sounds.NATURE)[0].stop()
	_snapshot("sit", {"time_text": "summer day 5, year 1, 23:30"})
	_sounds._sing(_model, Vector3.ZERO, [Vector2(8.0, 0.0)])
	assert_eq(_playing(Sounds.NATURE).size(), 0, "asleep")


func test_the_trees_are_not_counted_on_every_frame() -> void:
	_snapshot("sit")
	var asked := []
	var trees := func() -> Array:
		asked.append(true)
		return [Vector2(8.0, 0.0)]
	_sounds._bird_in = 1.0
	for i in 21:
		_sounds.go(0.05, _model, _view._daylight.look, _view._camera.position, _view.bodies, trees)
	assert_between(asked.size(), 1, 4, "for the leaves now and then, and for a bird")


func test_in_fast_speed_only_wind_and_sea() -> void:
	_snapshot("chop", {"speed": FAST})
	_view._camera.position = Vector3(2.0, 3.0, 12.0)
	_sounds._bird_in = 0.0
	for i in 100:
		var trees := func() -> Array: return [Vector2(8.0, 0.0)]
		_sounds.go(0.05, _model, _view._daylight.look, _view._camera.position, _view.bodies, trees)
		_view._crowd.draw(0.05, _view._camera, {}, [])
	assert_eq(_playing(Sounds.VILLAGE).size() + _playing(Sounds.NATURE).size(), 0)
	assert_gt(_sounds._wind.volume_db, Sounds.SILENT)


func test_each_part_has_a_volume() -> void:
	var bus := AudioServer.get_bus_index(Sounds.VILLAGE)
	Sounds.set_volume(Sounds.VILLAGE, 0.5)
	assert_almost_eq(AudioServer.get_bus_volume_db(bus), -6.0, 0.1)
	Sounds.set_volume(Sounds.VILLAGE, 0.0)
	assert_true(AudioServer.is_bus_mute(bus))
	Sounds.set_volume(Sounds.VILLAGE, 1.0)
	assert_false(AudioServer.is_bus_mute(bus))


## Lets time go by for the sounds alone, and stops each one when it has begun. Returns which began.
func _hear(seconds: float, trees := []) -> Array[String]:
	var found: Array[String] = []
	var look: Dictionary = _view._daylight.look
	for i in ceili(seconds / 0.1):
		_sounds.go(0.1, _model, look, _view._camera.position, {}, func() -> Array: return trees)
		for voice in _playing(Sounds.NATURE):
			found.append(voice.stream.resource_path.get_file().rstrip("123.wav").trim_suffix("_"))
			voice.stop()
	return found


func test_rain_is_as_loud_as_it_falls() -> void:
	assert_eq(Sounds.rain_at(0.0, 3.0), Sounds.SILENT)
	assert_gt(Sounds.rain_at(1.0, 3.0), Sounds.rain_at(0.3, 3.0))
	assert_gt(Sounds.rain_at(1.0, 3.0), Sounds.rain_at(1.0, 200.0), "softer from high above")
	_view._camera.position = Vector3(2.0, 3.0, 12.0)
	_snapshot("sit", {"weather": {"kind": "rain"}})
	_hear(6.0)
	assert_gt(_sounds._rain.volume_db, -20.0)
	_snapshot("sit")
	_hear(6.0)
	assert_eq(_sounds._rain.volume_db, Sounds.SILENT)


func test_leaves_rustle_close_to_a_tree_when_the_wind_blows() -> void:
	assert_eq(Sounds.leaves_at(1.0, INF), Sounds.SILENT)
	assert_eq(Sounds.leaves_at(0.0, 2.0), Sounds.SILENT)
	assert_gt(Sounds.leaves_at(1.0, 2.0), Sounds.leaves_at(1.0, 15.0))
	assert_gt(Sounds.leaves_at(1.0, 2.0), Sounds.leaves_at(0.3, 2.0))


func test_it_only_thunders_in_a_storm() -> void:
	_view._camera.position = Vector3(2.0, 3.0, 12.0)
	_snapshot("sit", {"weather": {"kind": "rain"}})
	assert_eq(_hear(120.0), [] as Array[String])
	_snapshot("sit", {"weather": {"kind": "storm"}})
	var heard := _hear(400.0)
	assert_between(heard.size(), 10, 40)
	assert_true("thunder_near" in heard and "thunder_far" in heard)
	assert_false("cricket" in heard or "bird" in heard)


func test_crickets_sing_on_a_dry_summer_night_near_the_ground() -> void:
	_view._camera.position = Vector3(2.0, 3.0, 12.0)
	_snapshot("sit")
	assert_false("cricket" in _hear(20.0), "not by day")
	_snapshot("sit", {"time_text": "summer day 5, year 1, 23:30"})
	assert_true("cricket" in _hear(20.0))
	_view._camera.position.y = 60.0
	assert_false("cricket" in _hear(20.0), "nobody hears them from up there")
	_view._camera.position.y = 3.0
	_snapshot("sit", {"time_text": "autumn day 5, year 1, 23:30"})
	assert_false("cricket" in _hear(20.0))


func test_no_weather_in_fast_speed() -> void:
	_view._camera.position = Vector3(2.0, 3.0, 12.0)
	_snapshot("sit", {"weather": {"kind": "storm"}, "speed": FAST})
	assert_eq(_hear(100.0), [] as Array[String])
	assert_eq(_sounds._rain.volume_db, Sounds.SILENT)


## Which sounds somebody makes who does this for some seconds, and how many of them.
func _work(doing: String, where: String, seconds: float, is_behind := false) -> Dictionary:
	_snapshot(doing, {"villagers": [_worker(doing, where)]})
	# Only now: in the very first frame the camera arrives somewhere by itself.
	_view._camera.look_at_from_position(
		Vector3(2.0, 3.0, 12.0), Vector3(2.0, 1.0, 21.0 if is_behind else 3.0)
	)
	var found := {}
	for i in int(seconds / 0.05):
		for blow: Array in _sounds._blows(_view._camera.position, _view.bodies, 0.05):
			found[blow[1]] = found.get(blow[1], 0) + 1
		_view._crowd.draw(0.05, _view._camera, {}, [])
	return found


func _worker(doing: String, where: String) -> Dictionary:
	var mira := {"id": "mira", "x": 2.0, "z": 3.0, "activity": "", "needs": {}, "doing": doing}
	return mira.merged({"place": where})


func test_each_work_sounds_like_what_it_falls_on() -> void:
	var shop := {"id": "shop", "label": "", "x": 40.0, "z": 0.0, "radius": 4.0, "provides": []}
	shop.merge({"building": "workshop", "w": 6, "d": 5})
	# After the first frame, so that it isn't built: she'd walk there, and nobody would hear her.
	_snapshot("sit")
	_model.places = [shop]
	for case: Array in [
		["dig", "quarry_1", "pick"],
		["dig", "clay_pit", "spade"],
		["craft", "shop", "anvil"],
		["craft", "somewhere", "hammer"],
		["harvest", "field_1", "sickle"],
		["fish", "fishing_spot", "plop"],
	]:
		var heard := _work(case[0], case[1], 13.0)
		assert_eq(heard.keys(), [case[2]], "%s at %s" % [case[0], case[1]])
		var seconds: float = _view.bodies["mira"].move_data(case[0])["seconds"]
		var each: int = 3 if case[0] == "craft" else 1
		assert_almost_eq(heard.get(case[2], 0), int(13.0 / seconds) * each, each + 1)


func test_who_only_talks_or_walks_makes_no_blow() -> void:
	for doing: String in ["talk", "sit", "gather", "walk"]:
		assert_eq(_work(doing, "", 5.0), {}, doing)


func test_gulls_cry_over_the_sea_by_day() -> void:
	_view._camera.position = Vector3(2.0, 3.0, 12.0)
	_snapshot("sit")
	assert_false("gull" in _hear(60.0), "an island without hills has no shore")
	var heights := range(3600).map(func(_i: int) -> int: return 40)
	var ground := {"size": 60, "cell": 2.0, "heights": heights, "trodden": [], "water": []}
	_model.apply("ground", ground, 0)
	_snapshot("sit")
	assert_true("gull" in _hear(120.0))
	_sounds._cry(_model, _view._camera.position)
	var at: Vector3 = _playing(Sounds.NATURE)[0].position
	assert_gt(Vector2(at.x, at.z).length(), 60.0, "out over the water")
	assert_gt(at.z, 0.0, "on the side where he is")
	_playing(Sounds.NATURE)[0].stop()
	_snapshot("sit", {"time_text": "summer day 5, year 1, 23:30"})
	assert_false("gull" in _hear(60.0), "they sleep")


func test_one_also_hears_who_works_behind_him() -> void:
	var heard := _work("chop", "", 13.0, true)
	assert_false(_view.bodies["mira"].is_seen)
	assert_almost_eq(heard.get("axe", 0), 8, 1, "as many blows as in front of the camera")
	_view._camera.look_at_from_position(Vector3(2.0, 3.0, 12.0), Vector3(2.0, 1.0, 3.0))
	var blows := 0
	for i in 60:
		_view._crowd.draw(0.05, _view._camera, {}, [])
		blows += _sounds._blows(_view._camera.position, _view.bodies, 0.05).size()
	assert_between(blows, 1, 3, "turning round to them makes no extra ones")
