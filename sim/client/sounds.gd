extends Node3D
## What one hears (#529): wind, sea and rain all around, the leaves of trees close by, thunder in a
## storm, a bird by day and crickets on a summer night, and the blows of people who work, from
## where they work and just when they strike. The files are made in art/sound.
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
const BUSES: Array[String] = [NATURE, VILLAGE]

## What a movement sounds like when it strikes, by the word in moves.json.
const BLOWS := {
	"chop": "axe",
	"build": "hammer",
	"craft": "hammer",
	"dig": "pick",
	"harvest": "sickle",
	"fish": "plop",
}
## When it's to be heard, as shares of the movement's time, where that isn't the moment that the
## hand gets to fast: a swish begins with the swing, and the float dips when the rod does.
const TIMES := {"harvest": [0.13], "fish": [0.66]}
## Clay doesn't ring, and in the workshop the hammer falls on iron.
const CLAY_PIT := "clay_pit"
const WORKSHOP := "workshop"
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
## Rain, and wind in the trees, for the nearest one so many metres away.
const RAIN_LOUDEST := -9.0
const LEAVES_LOUDEST := -11.0
const LEAVES_REACH := 20.0
## How much softer everything is under snow, in decibels.
const HUSH := 6.0
## In a storm it thunders every so many seconds. It's close by for this share of the times.
const THUNDER_EVERY := Vector2(11.0, 34.0)
const CLOSE_THUNDER := 0.35
const THUNDER_NEAR := 13.0
const THUNDER_FAR := 24.0
const THUNDER_HEARS := 500.0
## Crickets sit in the grass around whoever listens close to the ground, on a dry summer night.
const CRICKET_EVERY := Vector2(0.7, 2.6)
const CRICKET_NEAR := Vector2(6.0, 18.0)
const CRICKET_HEARS := 30.0
const CRICKET_UP := 25.0
const NIGHT := 0.6
const SHORE := 6.0
## How often it looks for the nearest tree, in seconds.
const TREES_EVERY := 0.5
## A gull cries out over the sea, on the side where he is: this far from the shore, so high up, and
## up to so far to each side, in radians.
const GULL_EVERY := Vector2(14.0, 45.0)
const GULL_OUT := 14.0
const GULL_UP := 9.0
const GULL_ASIDE := 0.7
const GULL_HEARS := 130.0
## How fast wind and sea get louder, in decibels a second.
const FOLLOWS := 12.0

var _model: ViewModel
var _wind := AudioStreamPlayer.new()
var _sea := AudioStreamPlayer.new()
var _rain := AudioStreamPlayer.new()
var _leaves := AudioStreamPlayer.new()
var _voices: Array[AudioStreamPlayer3D] = []
var _streams: Dictionary[String, AudioStream] = {}
var _last_version := {}  # sound -> the version played last
var _moments := {}  # villager id -> [movement, where in it they were]
var _blow_times := {}  # movement -> when it strikes, as shares of its time
var _bird_in := BIRD_EVERY.x
var _thunder_in := THUNDER_EVERY.x / 2.0
var _cricket_in := CRICKET_EVERY.x
var _gull_in := GULL_EVERY.x
var _trees_in := 0.0
var _nearest_tree := INF  # how far away it is, in metres
var _random := RandomNumberGenerator.new()


func _init() -> void:
	_make_buses()
	for loop: Array in [[_wind, "wind"], [_sea, "waves"], [_rain, "rain"], [_leaves, "leaves"]]:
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


## Whoever comes first, the sounds or the sliders, makes them.
static func _make_buses() -> void:
	for bus in BUSES:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)


## How loud one part of it is, from 0 to 1: "Nature" or "Village", or "Master" for all of it.
static func set_volume(bus: String, share: float) -> void:
	_make_buses()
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
	_model = model
	if look.is_empty() or model.tick < 0:
		return
	var up := camera.y - model.hills.height_at(camera.x, camera.z)
	var most := FOLLOWS * delta
	var hush: float = HUSH * look.get("snow", 0.0)
	_wind.volume_db = move_toward(_wind.volume_db, wind_at(look["wind"], up) - hush, most)
	var off := model.island_radius - Vector2(camera.x, camera.z).length()
	_sea.volume_db = move_toward(_sea.volume_db, sea_at(off, up, look["wind"]) - hush, most)
	var is_fast := model.is_fast()
	_look_for_trees(delta, camera, trees)
	var rain := SILENT if is_fast else rain_at(look.get("rain", 0.0), up)
	var leaves := SILENT if is_fast else leaves_at(look["wind"], _nearest_tree) - hush
	_rain.volume_db = move_toward(_rain.volume_db, rain, most)
	_leaves.volume_db = move_toward(_leaves.volume_db, leaves, most)
	if is_fast:
		_moments.clear()
		return
	for blow: Array in _blows(camera, bodies, delta):
		_say(blow[1], blow[2], VILLAGE, HEARS)
	_bird_in -= delta
	if _bird_in <= 0.0:
		_bird_in = _random.randf_range(BIRD_EVERY.x, BIRD_EVERY.y)
		_sing(model, camera, trees.call())
	_gull_in -= delta
	if _gull_in <= 0.0:
		_gull_in = _random.randf_range(GULL_EVERY.x, GULL_EVERY.y)
		_cry(model, camera)
	_thunder(delta, model, camera)
	_chirp(delta, model, look, camera, up)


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


## How loud the rain is, in decibels, from 0 for none to 1. High up one is over most of it.
static func rain_at(rain: float, up: float) -> float:
	var much := rain * (1.0 - 0.7 * smoothstep(40.0, 160.0, up))
	return SILENT if much <= 0.02 else RAIN_LOUDEST + linear_to_db(sqrt(much))


## How loud the leaves are, for a tree so many metres away.
static func leaves_at(wind: float, away: float) -> float:
	var much := (1.0 - clampf(away / LEAVES_REACH, 0.0, 1.0)) * clampf(wind, 0.0, 1.0)
	return SILENT if much <= 0.01 else LEAVES_LOUDEST + linear_to_db(sqrt(much))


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
## Whoever works behind the camera isn't animated, but one hears them all the same: for them the
## time goes on here.
func _blows(camera: Vector3, bodies: Dictionary, delta := 0.0) -> Array:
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
		if not person.is_seen and not before.is_empty() and before[0] == word:
			now = fposmod(before[1] + delta / person.move_data(word)["seconds"], 1.0)
		_moments[id] = [word, now]
		var far := person.position.distance_to(camera)
		if far > HEARS or before.is_empty() or before[0] != word:
			continue
		if word not in _blow_times:
			_blow_times[word] = TIMES.get(word, blow_times(person.move_data(word)))
		for time: float in _blow_times[word]:
			if has_passed(time, before[1], now):
				found.append([far, _sound_of(word, id), person.position + Vector3.UP * 0.6])
	found.sort_custom(func(one: Array, other: Array) -> bool: return one[0] < other[0])
	return found


## The sound of a blow, by what it falls on.
func _sound_of(word: String, id: String) -> String:
	var where: String = _model.villagers[id].place if id in _model.villagers else ""
	if word == "dig" and where == CLAY_PIT:
		return "spade"
	if word == "craft":
		for place: Dictionary in _model.places:
			if place["id"] == where and place.get("building", "") == WORKSHOP:
				return "anvil"
	return BLOWS[word]


## A bird in a tree that isn't far, while birds are out.
func _sing(model: ViewModel, camera: Vector3, trees: Array) -> void:
	if not _birds_are_out(model):
		return
	var here := Vector2(camera.x, camera.z)
	var near := trees.filter(func(at: Vector2) -> bool: return at.distance_to(here) < BIRD_NEAR)
	if near.is_empty():
		return
	var tree: Vector2 = near[_random.randi() % near.size()]
	_say("bird", model.on_ground(tree) + Vector3.UP * BIRD_UP, NATURE, BIRD_HEARS)


static func _birds_are_out(model: ViewModel) -> bool:
	var weather: String = model.weather.get("kind", "clear")
	var season: String = model.date()["season"]
	return SmallLife.who(season, model.hour() * 60.0, weather)["birds"] > 0.0


func _cry(model: ViewModel, camera: Vector3) -> void:
	if not _birds_are_out(model) or model.hills.is_flat():
		return  # without hills there's no shore either
	var way := Vector2(camera.x, camera.z).normalized()
	if way.is_zero_approx():
		way = Vector2.DOWN
	way = way.rotated(_random.randf_range(-GULL_ASIDE, GULL_ASIDE))
	var out := way * (model.island_radius + GULL_OUT)
	_say("gull", Vector3(out.x, GULL_UP, out.y), NATURE, GULL_HEARS)


func _look_for_trees(delta: float, camera: Vector3, trees: Callable) -> void:
	_trees_in -= delta
	if _trees_in > 0.0:
		return
	_trees_in = TREES_EVERY
	_nearest_tree = INF
	for tree: Vector2 in trees.call():
		var there := Vector3(tree.x, camera.y, tree.y)
		_nearest_tree = minf(_nearest_tree, there.distance_to(camera))
	# A tree is about as high as people see it from, and from far above one hears none.
	_nearest_tree += maxf(camera.y - LEAVES_REACH, 0.0)


## Nobody knows where the lightning is, so it comes from anywhere around.
func _thunder(delta: float, model: ViewModel, camera: Vector3) -> void:
	if model.weather.get("kind", "") != "storm" or model.date()["season"] == "winter":
		return
	_thunder_in -= delta
	if _thunder_in > 0.0:
		return
	_thunder_in = _random.randf_range(THUNDER_EVERY.x, THUNDER_EVERY.y)
	var is_close := _random.randf() < CLOSE_THUNDER
	var way := Vector3.BACK.rotated(Vector3.UP, _random.randf() * TAU)
	var there := camera + way * (THUNDER_NEAR if is_close else THUNDER_FAR)
	_say("thunder_near" if is_close else "thunder_far", there, NATURE, THUNDER_HEARS)


func _chirp(delta: float, model: ViewModel, look: Dictionary, camera: Vector3, up: float) -> void:
	var is_dry: bool = look.get("rain", 0.0) <= 0.02 and model.weather.get("kind", "") != "storm"
	var is_night: bool = look.get("stars", 0.0) > NIGHT
	if not is_dry or not is_night or model.date()["season"] != "summer" or up > CRICKET_UP:
		return
	_cricket_in -= delta
	if _cricket_in > 0.0:
		return
	_cricket_in = _random.randf_range(CRICKET_EVERY.x, CRICKET_EVERY.y)
	var far := _random.randf_range(CRICKET_NEAR.x, CRICKET_NEAR.y)
	var at := Vector2(camera.x, camera.z) + Vector2.from_angle(_random.randf() * TAU) * far
	if at.length() < model.island_radius - SHORE and not model.hills.is_wet(at):
		_say("cricket", model.on_ground(at), NATURE, CRICKET_HEARS)


## Plays a sound there, if one of the voices is free. Whoever comes last is left out, because
## the nearest have come first.
func _say(sound: String, where: Vector3, bus: String, hears: float) -> void:
	for voice in _voices:
		if voice.playing:
			continue
		voice.stream = _stream("%s_%d" % [sound, _version_of(sound)])
		voice.bus = bus
		voice.max_distance = hears
		voice.pitch_scale = _random.randf_range(1.0 - UNEVEN, 1.0 + UNEVEN)
		voice.position = where
		voice.play()
		return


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
