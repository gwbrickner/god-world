extends "people_case.gd"
## Layers, rhythm and space, by numbers (#529): Graeson heard that the sounds are repeated.

const AllAround := preload("res://client/all_around.gd")
const Rhythm := preload("res://client/rhythm.gd")
const SoundLayer := preload("res://client/sound_layer.gd")
const Sounds := preload("res://client/sounds.gd")

const CHOP := 1.5  # a swing, in seconds
const STRIKES := 0.56  # when in it

var _sounds: Sounds


func before_each() -> void:
	super()
	_sounds = _view._sounds
	_sounds._random.seed = 5


func _playing(bus: String) -> Array:
	return _sounds._voices.filter(
		func(voice: AudioStreamPlayer3D) -> bool: return voice.playing and voice.bus == bus
	)


## When a layer goes on to the next file, for so many seconds.
func _changes(sound: String, seconds: float) -> Array[float]:
	var layer: SoundLayer = _sounds._around.layers[sound]
	var found: Array[float] = []
	var last := layer._now
	for i in int(seconds / 0.1):
		layer.go(0.1, -10.0)
		if layer._now != last:
			found.append(i * 0.1)
			last = layer._now
	return found


func test_wind_and_sea_are_no_loops() -> void:
	var changes := {}
	for sound: String in ["wind_low", "wind_gust", "sea_surf"]:
		changes[sound] = _changes(sound, 600.0)
		var lengths := {}
		for i in range(1, changes[sound].size()):
			lengths[snappedf(changes[sound][i] - changes[sound][i - 1], 0.1)] = true
		assert_gt(changes[sound].size(), 25, sound)
		assert_gt(lengths.size(), changes[sound].size() / 2.0, "hardly two are equally long")
	var together: Array = changes["wind_low"].filter(
		func(at: float) -> bool:
			return changes["wind_gust"].any(
				func(other: float) -> bool: return absf(other - at) < 0.3
			)
	)
	assert_lt(together.size(), 6, "the two layers hardly ever change together")


func test_a_layer_never_has_a_hole() -> void:
	var layer: SoundLayer = _sounds._around.layers["sea_surf"]
	var most: float = AllAround.LAYERS["sea_surf"] + 0.1
	for i in 1200:
		layer.go(0.1, -10.0)
		if i > 80:
			var power := 0.0
			for player in layer._players:
				power += db_to_linear(player.volume_db) ** 2
			assert_between(linear_to_db(sqrt(power)), -10.0 - most, -10.0 + most)
	layer.go(100.0, AllAround.SILENT)
	assert_false(layer.is_playing())


func _loudest(rain: Dictionary) -> String:
	var best: String = rain.keys()[0]
	var power := 0.0
	for sound: String in rain:
		power += db_to_linear(rain[sound]) ** 2
		best = sound if rain[sound] > rain[best] else best
	assert_almost_eq(linear_to_db(sqrt(power)), AllAround.RAIN_LOUDEST, 0.2, "always as much")
	return best


func test_rain_falls_on_what_is_around() -> void:
	assert_eq(AllAround.rain_at(0.0, 3.0, 2.0, 40.0), {})
	assert_eq(_loudest(AllAround.rain_at(1.0, 3.0, 1.0, 40.0)), "rain_roof")
	assert_eq(_loudest(AllAround.rain_at(1.0, 3.0, INF, 40.0)), "rain_grass")
	assert_eq(_loudest(AllAround.rain_at(1.0, 3.0, INF, -3.0)), "rain_water")


## When each of them strikes, over so many seconds.
func _strikes(who: Array[String], seconds: float) -> Dictionary:
	var random := RandomNumberGenerator.new()
	random.seed = 11
	var rhythm := Rhythm.new(random)
	var found := {}
	var at := {}
	for i in int(seconds / 0.02):
		for id in who:
			var before: float = at.get_or_add(id, 0.0)
			var tempo := rhythm.go(id, 0.02)
			at[id] = 0.0 if rhythm.is_resting(id) else fposmod(before + 0.02 * tempo / CHOP, 1.0)
			if at[id] > 0.0 and Sounds.has_passed(STRIKES, before, at[id]):
				found.get_or_add(id, []).append(i * 0.02)
	return found


func test_people_do_not_work_like_machines() -> void:
	var blows: Array = _strikes(["tom"] as Array[String], 600.0)["tom"]
	var swings := []
	var rests := 0
	for i in range(1, blows.size()):
		var gap: float = blows[i] - blows[i - 1]
		if gap > 3.0:
			rests += 1
		else:
			swings.append(gap)
	assert_between(rests, 9, 26, "a rest every half a minute or so")
	assert_lt(swings.min(), 1.42)
	assert_gt(swings.max(), 1.6, "no two swings alike")


func test_two_never_strike_together_for_long() -> void:
	var found := _strikes(["tom", "ana"] as Array[String], 1200.0)
	var longest := 0
	var run := 0
	for blow: float in found["tom"]:
		var is_together: bool = found["ana"].any(
			func(other: float) -> bool: return absf(other - blow) < 0.06
		)
		run = run + 1 if is_together else 0
		longest = maxi(longest, run)
	assert_between(longest, 1, 5)


func test_one_sees_the_rest_too() -> void:
	_introduce()
	_snapshot({"doing": "chop"})
	_wait(2.0)
	assert_eq(_person().word(), "chop")
	_view._crowd._rhythm.has_rests = true
	_view._crowd._rhythm._rests_in["tom"] = -4.0
	_wait(2.0)
	assert_ne(_person().word(), "chop")
	_wait(3.0)
	assert_eq(_person().word(), "chop")


func test_behind_a_house_it_is_muffled() -> void:
	var house := {"id": "h", "label": "", "building": "house", "x": 0, "z": -20, "radius": 4}
	_introduce({}, [house.merged({"provides": [], "w": 6, "d": 5, "look": 0})])
	_snapshot({})
	_wait(0.1)
	var there := Vector3(0.0, 1.0, -28.0)
	var here := Vector3(0.0, 1.7, -8.0)
	assert_true(_sounds.is_behind_a_house(there, here))
	assert_false(_sounds.is_behind_a_house(there, Vector3(0.0, 40.0, -20.0)), "over the roof")
	assert_false(_sounds.is_behind_a_house(Vector3(12.0, 1.0, -28.0), Vector3(12.0, 1.7, -8.0)))
	_sounds._strike("axe", there, Sounds.VILLAGE, here)
	assert_eq(_playing(Sounds.VILLAGE + Sounds.BEHIND).size(), 1)
	var i := AudioServer.get_bus_index(Sounds.VILLAGE + Sounds.BEHIND)
	assert_eq(AudioServer.get_bus_send(i), StringName(Sounds.VILLAGE), "so the slider counts")
	assert_true(AudioServer.get_bus_effect(i, 0) is AudioEffectLowPassFilter)


func test_blows_are_stronger_and_weaker_and_dull_from_far_away() -> void:
	var loud := {}
	for i in 30:
		_sounds._strike("axe", Vector3.ZERO, Sounds.VILLAGE, Vector3.ZERO)
		var voice: AudioStreamPlayer3D = _playing(Sounds.VILLAGE)[0]
		loud[snappedf(voice.volume_db, 0.5)] = true
		assert_between(voice.volume_db, Sounds.WEAKER, 0.0)
		voice.stop()
	assert_gt(loud.size(), 6)
	var cutoffs := []
	for far: float in [2.0, 40.0]:
		var at := _sounds._listener() + Vector3(far, 0.0, 0.0)
		_sounds._say("axe", at, Sounds.VILLAGE, Sounds.HEARS)
		var voice: AudioStreamPlayer3D = _playing(Sounds.VILLAGE)[0]
		cutoffs.append(voice.attenuation_filter_cutoff_hz)
		voice.stop()
	assert_gt(cutoffs[0], cutoffs[1] * 2.0)


func test_a_bird_answers_from_another_tree() -> void:
	_introduce()
	_snapshot({}, {}, {"time_text": "summer day 5, year 1, 12:00"})
	_view._daylight.skip()
	var trees := func() -> Array: return [Vector2(8.0, 0.0), Vector2(-8.0, 0.0)]
	assert_true(_sounds._sing(_model, Vector3.ZERO, trees.call()))
	var first := _sounds._sang
	_playing(Sounds.NATURE)[0].stop()
	_sounds._bird_in = 60.0
	_sounds._wave_in = 60.0
	_sounds._answer_in = 1.0
	for i in 25:
		_sounds.go(0.05, _model, _view._daylight.look, Vector3(0.0, 3.0, 0.0), {}, trees)
	assert_ne(_sounds._sang, first)
	assert_eq(_playing(Sounds.NATURE).size(), 1)
	assert_almost_eq(_playing(Sounds.NATURE)[0].volume_db, Sounds.BIRD_SOFTER, 0.01)


func test_waves_run_up_the_beach_only_near_the_shore() -> void:
	_introduce()
	_sounds._roll_in(_model, Vector3(5.0, 3.0, 0.0))
	assert_eq(_playing(Sounds.NATURE).size(), 0)
	_sounds._roll_in(_model, Vector3(55.0, 3.0, 0.0))
	var voice: AudioStreamPlayer3D = _playing(Sounds.NATURE)[0]
	assert_almost_eq(Vector2(voice.position.x, voice.position.z).length(), 60.0, 0.1)
	assert_lt(voice.position.distance_to(Vector3(60.0, 0.0, 0.0)), Sounds.WAVE_ASIDE + 0.1)
