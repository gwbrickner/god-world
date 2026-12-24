extends Node3D
## What one hears (#529): wind and sea all around, a bird in a tree, and the blows of people who
## work, from where they work and just when they strike. The files are made in art/sound.
##
## Never a wall of noise: the nearest come first, and there are only so many voices. In fast speed
## only wind and sea are left, and from high up it's those and the birds.

const Person := preload("res://client/person.gd")
const SmallLife := preload("res://client/look/small_life.gd")
const ViewModel := preload("res://client/view_model.gd")

const FOLDER := "res://sounds/"
const VERSIONS := 3
const NATURE := "Nature"
const VILLAGE := "Village"
const MUSIC := "Music"
const BUSES: Array[String] = [NATURE, VILLAGE, MUSIC]

## What a movement sounds like when it strikes, by the word in moves.json.
const BLOWS := {"chop": "axe", "build": "hammer", "craft": "hammer"}
## So many blows and birds at once, and how far away one hears them, in metres.
const VOICES := 8
const HEARS := 42.0
const UNIT := 7.0
const BIRD_HEARS := 60.0
## No sound is twice the same: its pitch is off by up to this share.
const UNEVEN := 0.07

## How loud wind and sea are, in decibels, at their loudest and when they can't be heard.
const WIND_LOUDEST := -7.0
const WIND_CALM := -24.0
const SEA_LOUDEST := -6.0
const SILENT := -60.0
## The sea is loud at the shore, and gone so far inland or so high up, in metres.
const SEA_REACH := 45.0
const SEA_HEIGHT := 140.0
## Somebody says something in a tree every so many seconds.
const BIRD_EVERY := Vector2(2.5, 9.0)
const BIRD_NEAR := 32.0
const BIRD_UP := 4.0
## Thunder is at its loudest up to so many metres away, and only a roll from the second on.
const THUNDER := "thunder_far"
const CLOSE_THUNDER := Vector2(20.0, 90.0)
## How fast wind and sea get louder, in decibels a second.
const FOLLOWS := 12.0

var _wind := AudioStreamPlayer.new()
var _sea := AudioStreamPlayer.new()
var _voices: Array[AudioStreamPlayer3D] = []
var _streams: Dictionary[String, AudioStream] = {}
var _last_version := {}  # sound -> the version played last
var _moments := {}  # villager id -> [movement, where in it they were]
var _blow_times := {}  # movement -> when it strikes, as shares of its time
var _bird_in := BIRD_EVERY.x
var _random := RandomNumberGenerator.new()


func _init() -> void:
	make_buses()
	for loop: Array in [[_wind, "wind"], [_sea, "waves"]]:
		loop[0].stream = _stream(loop[1])
		loop[0].bus = NATURE
		loop[0].volume_db = SILENT
		loop[0].autoplay = true
		add_child(loop[0])
	for i in VOICES:
		var voice := AudioStreamPlayer3D.new()
		voice.unit_size = UNIT
		voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		_voices.append(voice)
		add_child(voice)


## Nothing goes on sounding once the app is put away.
func _exit_tree() -> void:
	for player: Node in get_children():
		player.stop()
		player.stream = null
	_streams.clear()


## Whoever comes first, the sounds or the sliders, makes them.
static func make_buses() -> void:
	for bus in BUSES:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)


## How loud one part of it is, from 0 to 1: "Nature", "Village" or "Music", or "Master" for all
## of it.
static func set_volume(bus: String, share: float) -> void:
	make_buses()
	var i := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_mute(i, share <= 0.0)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(share, 0.001)))


## Once a frame. `trees` gives where birds can sit: () -> Array of Vector2. It's only asked when
## one is about to sing.
func go(
	delta: float,
	model: ViewModel,
	look: Dictionary,
	camera: Vector3,
	bodies: Dictionary,
	trees: Callable
) -> void:
	if look.is_empty() or model.tick < 0:
		return
	var up := camera.y - model.hills.height_at(camera.x, camera.z)
	var most := FOLLOWS * delta
	_wind.volume_db = move_toward(_wind.volume_db, wind_at(look["wind"], up), most)
	var off := model.island_radius - Vector2(camera.x, camera.z).length()
	_sea.volume_db = move_toward(_sea.volume_db, sea_at(off, up, look["wind"]), most)
	if model.is_fast():
		_moments.clear()
		return
	for blow: Array in _blows(camera, bodies):
		_say(blow[1], blow[2], VILLAGE, HEARS)
	_bird_in -= delta
	if _bird_in <= 0.0:
		_bird_in = _random.randf_range(BIRD_EVERY.x, BIRD_EVERY.y)
		_sing(model, camera, trees.call())


## How loud the wind is, in decibels: as strong as it blows, and stronger high up.
static func wind_at(wind: float, up: float) -> float:
	var strong := clampf(wind + 0.25 * smoothstep(15.0, 80.0, up), 0.0, 1.0)
	return lerpf(WIND_CALM, WIND_LOUDEST, sqrt(strong)) if wind > 0.0 else SILENT


## How loud the sea is so far inland, or out over it when `off` is below 0, and so high up.
static func sea_at(off: float, up: float, wind: float) -> float:
	var near := 1.0 - clampf(maxf(off, 0.0) / SEA_REACH, 0.0, 1.0)
	# From high up one hears it everywhere, but softly.
	near = maxf(near, 0.35 * smoothstep(12.0, 45.0, up))
	near *= 1.0 - smoothstep(SEA_HEIGHT * 0.3, SEA_HEIGHT, up)
	if near <= 0.01:
		return SILENT
	return SEA_LOUDEST + linear_to_db(near * lerpf(0.7, 1.0, clampf(wind, 0.0, 1.0)))


## When a movement strikes, as shares of its time: the moments that the hand gets to fast.
static func blow_times(move: Dictionary) -> Array[float]:
	var found: Array[float] = []
	for moment: Array in move.get("moments", {}).get("right_hand", []):
		if "fast" in moment:
			found.append(moment[0])
	return found


## Whether a time was passed on the way from one moment of a movement to the next. The movement
## begins again after its end.
static func has_passed(time: float, before: float, now: float) -> bool:
	if now >= before:
		return before < time and time <= now
	return time > before or time <= now


## Who strikes in this frame and is near enough to be heard: [how far, the sound, where], the
## nearest first.
func _blows(camera: Vector3, bodies: Dictionary) -> Array:
	var found := []
	for id: String in _moments.keys():
		if id not in bodies:
			_moments.erase(id)
	for id: String in bodies:
		var person := bodies[id] as Person
		if person == null or not person.visible or person.word() not in BLOWS:
			_moments.erase(id)
			continue
		var word := person.word()
		var now := person.moment()
		var before: Array = _moments.get(id, [])
		_moments[id] = [word, now]
		var far := person.position.distance_to(camera)
		if far > HEARS or before.is_empty() or before[0] != word:
			continue
		if word not in _blow_times:
			_blow_times[word] = blow_times(person.move_data(word))
		for time: float in _blow_times[word]:
			if has_passed(time, before[1], now):
				found.append([far, BLOWS[word], person.position + Vector3.UP * 0.6])
	found.sort_custom(func(one: Array, other: Array) -> bool: return one[0] < other[0])
	return found


## A bird in a tree that isn't far, while birds are out.
func _sing(model: ViewModel, camera: Vector3, trees: Array) -> void:
	var weather: String = model.weather.get("kind", "clear")
	var season: String = model.date()["season"]
	if SmallLife.who(season, model.hour() * 60.0, weather)["birds"] == 0.0:
		return
	var here := Vector2(camera.x, camera.z)
	var near := trees.filter(func(at: Vector2) -> bool: return at.distance_to(here) < BIRD_NEAR)
	if near.is_empty():
		return
	var tree: Vector2 = near[_random.randi() % near.size()]
	_say("bird", model.on_ground(tree) + Vector3.UP * BIRD_UP, NATURE, BIRD_HEARS)


## Plays a sound there, if one of the voices is free. Whoever comes last is left out, because
## the nearest have come first.
func _say(
	sound: String, where: Vector3, bus: String, hears: float, louder := 0.0, faster := 1.0
) -> void:
	for voice in _voices:
		if voice.playing:
			continue
		voice.stream = _stream("%s_%d" % [sound, _version_of(sound)])
		voice.bus = bus
		voice.max_distance = hears
		voice.volume_db = louder
		voice.pitch_scale = _random.randf_range(1.0 - UNEVEN, 1.0 + UNEVEN) * faster
		voice.position = where
		voice.play()
		return


## His own lightning has struck there. It comes from the right side, and over the whole island:
## loud and short close by, and only the roll from far away.
func thunder(where: Vector3, camera: Vector3) -> void:
	var far := camera.distance_to(where)
	var close := 1.0 - smoothstep(CLOSE_THUNDER.x, CLOSE_THUNDER.y, far)
	var from := camera + camera.direction_to(where) * minf(far, UNIT)
	_say(THUNDER, from, NATURE, BIRD_HEARS, lerpf(-9.0, 4.0, close), lerpf(1.0, 1.35, close))


## Any but the last one.
func _version_of(sound: String) -> int:
	var version := _random.randi_range(1, VERSIONS - 1)
	if version >= _last_version.get(sound, VERSIONS):
		version += 1
	_last_version[sound] = version
	return version


## Null while the project was never imported, and then it's quiet.
func _stream(file: String) -> AudioStream:
	if file not in _streams:
		var path := FOLDER + file + ".wav"
		_streams[file] = load(path) if ResourceLoader.exists(path) else null
	return _streams[file]
