extends GutTest
## What plays where and when (#529). Nobody here can hear it.

const AllAround := preload("res://client/all_around.gd")
const Animals := preload("res://client/look/animals.gd")
const Beast := preload("res://client/beast.gd")
const IslandView := preload("res://client/island_view.gd")
const Person := preload("res://client/person.gd")
const SoundFiles := preload("res://client/sound_files.gd")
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


func test_what_the_game_needs_is_there() -> void:
	var needed := ["axe", "hammer", "bird", "sea_wave", "thunder_far", "wind_low", "wind_gust"]
	for sound: String in needed + ["sea_surf", "rain_grass", "rain_roof", "rain_water"]:
		assert_true(_sounds._files.has(sound), sound)
		for file: String in _sounds._files.groups[sound]:
			assert_not_null(_sounds._files._stream(file), file)
	for sound: String in ["axe", "hammer", "anvil", "pick", "sea_wave"]:
		assert_gt(_sounds._files.groups[sound].size(), SoundFiles.OTHERS, sound)
	for time: Array in [["summer", "day"], ["winter", "day"]]:
		var files := 0
		for kind in _sounds._files.kinds("bird", time[0], time[1]):
			files += _sounds._files.groups[kind].size()
		assert_gt(files, SoundFiles.OTHERS, "birds in %s, by %s" % time)
	assert_gt(_sounds._files.groups["bird_owl_night"].size(), SoundFiles.OTHERS)


func test_new_files_only_have_to_be_there() -> void:
	var names := ["axe_1.wav", "axe_12.ogg", "axe_ring_1.ogg", "bird_robin_spring_dawn_1.ogg"]
	names += ["bird_owl_night_2.ogg", "readme.txt", "wind.wav", "7.wav", "folder/"]
	var found := SoundFiles.groups_in(PackedStringArray(names))
	assert_eq(found["axe"], ["axe_1.wav", "axe_12.ogg"])
	assert_eq(found["axe_ring"], ["axe_ring_1.ogg"])
	assert_eq(found.size(), 4)
	var files := _sounds._files
	files.groups = found
	assert_eq(files.kinds("bird", "spring", "dawn"), ["bird_robin_spring_dawn"] as Array[String])
	assert_eq(files.kinds("bird", "summer", "night"), ["bird_owl_night"] as Array[String])
	assert_eq(files.kinds("bird", "autumn", "day"), [] as Array[String])
	assert_null(files.pick("anvil"), "what has no file is quiet")


func test_no_file_twice_within_five() -> void:
	var files := _sounds._files
	for sound: String in ["axe", "hammer", "anvil", "sea_wave", "thunder_far"]:
		var others := mini(SoundFiles.OTHERS, files.groups[sound].size() - 1)
		var last := []
		var heard := {}
		for i in 200:
			files.pick(sound)
			assert_does_not_have(last, files.last_file)
			heard[files.last_file] = true
			last.append(files.last_file)
			last = last.slice(-others)
		assert_eq(heard.size(), files.groups[sound].size(), "all of them come up")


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


func test_never_a_wall_of_noise() -> void:
	for i in 30:
		_sounds._say("hammer", Vector3.ZERO, Sounds.VILLAGE, Sounds.HEARS)
	assert_eq(_playing(Sounds.VILLAGE).size(), Sounds.VOICES)


func test_the_sea_is_loud_at_the_shore_and_the_wind_in_a_storm() -> void:
	var shore := AllAround.sea_at(1.0, 2.0, 0.25)
	assert_gt(shore, AllAround.sea_at(25.0, 2.0, 0.25))
	assert_eq(AllAround.sea_at(60.0, 2.0, 0.25), AllAround.SILENT, "in the middle of the island")
	assert_gt(AllAround.sea_at(60.0, 45.0, 0.25), -25.0, "softly from high up")
	assert_gt(AllAround.wind_at(1.0, 2.0), AllAround.wind_at(0.25, 2.0) + 5.0)
	assert_eq(AllAround.wind_at(0.0, 2.0), AllAround.SILENT, "switched off in effects.json")


func test_birds_sing_by_day_and_only_near_trees() -> void:
	_snapshot("sit")
	_sounds._sing(_model, Vector3.ZERO, [Vector2(80.0, 0.0)])
	assert_eq(_playing(Sounds.NATURE).size(), 0, "too far")
	_sounds._sing(_model, Vector3.ZERO, [Vector2(8.0, 0.0)])
	assert_eq(_playing(Sounds.NATURE).size(), 1)
	_playing(Sounds.NATURE)[0].stop()
	_sounds._files.groups.erase("bird_owl_night")
	_snapshot("sit", {"time_text": "summer day 5, year 1, 23:30"})
	_sounds._sing(_model, Vector3.ZERO, [Vector2(8.0, 0.0)])
	assert_eq(_playing(Sounds.NATURE).size(), 0, "asleep")


func test_the_trees_are_only_counted_when_a_bird_sings() -> void:
	_snapshot("sit")
	var asked := []
	var trees := func() -> Array:
		asked.append(true)
		return [Vector2(8.0, 0.0)]
	_sounds._bird_in = 1.0
	for i in 21:
		_sounds.go(0.05, _model, _view._daylight.look, _view._camera.position, _view.bodies, trees)
	assert_eq(asked.size(), 1)


func test_in_fast_speed_only_wind_and_sea() -> void:
	_snapshot("chop", {"speed": FAST})
	_view._camera.position = Vector3(2.0, 3.0, 12.0)
	_sounds._bird_in = 0.0
	for i in 100:
		var trees := func() -> Array: return [Vector2(8.0, 0.0)]
		_sounds.go(0.05, _model, _view._daylight.look, _view._camera.position, _view.bodies, trees)
		_view._crowd.draw(0.05, _view._camera, {}, [])
	assert_eq(_playing(Sounds.VILLAGE).size() + _playing(Sounds.NATURE).size(), 0)
	assert_gt(_sounds._around.layers["wind_low"].loudness, AllAround.SILENT)
	assert_eq(_sounds._around.layers["rain_grass"].loudness, AllAround.SILENT)


func test_each_part_has_a_volume() -> void:
	var bus := AudioServer.get_bus_index(Sounds.VILLAGE)
	Sounds.set_volume(Sounds.VILLAGE, 0.5)
	assert_almost_eq(AudioServer.get_bus_volume_db(bus), -6.0, 0.1)
	Sounds.set_volume(Sounds.VILLAGE, 0.0)
	assert_true(AudioServer.is_bus_mute(bus))
	Sounds.set_volume(Sounds.VILLAGE, 1.0)
	assert_false(AudioServer.is_bus_mute(bus))


func test_nothing_goes_on_sounding_when_the_app_closes() -> void:
	var sounds := Sounds.new()
	add_child(sounds)
	remove_child(sounds)
	for player: Node in sounds.find_children("*", "", true, false):
		if player is AudioStreamPlayer or player is AudioStreamPlayer3D:
			assert_false(player.playing)
			assert_null(player.stream)
	assert_eq(sounds._files._streams.size(), 0)
	sounds.free()


func test_all_birds_together_do_not_repeat_either() -> void:
	var files := _sounds._files
	var last := []
	for i in 200:
		files.pick_from("bird", files.kinds("bird", "summer", "day"))
		assert_does_not_have(last, files.last_file)
		assert_false("night" in files.last_file)
		last = (last + [files.last_file]).slice(-SoundFiles.OTHERS)


func test_an_owl_calls_at_night_now_and_then() -> void:
	_snapshot("sit", {"time_text": "summer day 5, year 1, 23:30"})
	assert_true(_sounds._sing(_model, Vector3.ZERO, [Vector2(8.0, 0.0)]))
	assert_string_contains(_sounds._files.last_file, "owl")
	_playing(Sounds.NATURE)[0].stop()
	_sounds._bird_in = 0.0
	var trees := func() -> Array: return [Vector2(8.0, 0.0)]
	_sounds.go(0.05, _model, _view._daylight.look, Vector3(0.0, 3.0, 0.0), {}, trees)
	assert_gte(_sounds._bird_in, Sounds.BIRD_EVERY.x * Sounds.SELDOM)


func test_an_animal_close_by_says_something() -> void:
	_snapshot("sit")
	for kind: String in ["sheep", "chicken", "goose", "dog"]:
		assert_true(_sounds._files.has(Sounds.ANIMAL + kind), kind)
	var library := _view._library
	var animals := Animals.new(library.model_set(), library.materials().palette)
	var herd := {}
	for kind: String in ["sheep", "dog"]:
		var beast: Beast = add_child_autofree(Beast.new(animals, {"kind": kind}, kind))
		beast.put(Vector2(4.0, 4.0), 0.0)
		beast.go(0.02, _model.hills.height_at, _view._camera)
		herd[kind] = beast
	_sounds.herds = [herd]
	_sounds._call_out(_model, Vector3(80.0, 2.0, 0.0))
	assert_eq(_playing(Sounds.NATURE).size(), 0, "too far away")
	herd["dog"].visible = false
	_sounds._call_out(_model, Vector3(0.0, 2.0, 0.0))
	assert_string_contains(_sounds._files.last_file, "sheep")
	assert_eq(_playing(Sounds.NATURE).size(), 1)
	_playing(Sounds.NATURE)[0].stop()
	_snapshot("sit", {"time_text": "summer day 5, year 1, 23:30"})
	_sounds._call_out(_model, Vector3(0.0, 2.0, 0.0))
	assert_eq(_playing(Sounds.NATURE).size(), 0, "sheep sleep at night")
	herd["dog"].visible = true
	_sounds._call_out(_model, Vector3(0.0, 2.0, 0.0))
	assert_string_contains(_sounds._files.last_file, "dog")
