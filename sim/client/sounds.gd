extends Node3D
## What one hears (#529): wind, sea and rain all around (all_around.gd), waves that run up the
## beach, birds that answer each other, thunder in a storm, and the blows of people who work, from
## where they work and just when they strike. Which files there are is up to the folder
## (sound_files.gd): what has none is simply quiet.
##
## Never a wall of noise: the nearest come first, and there are only so many voices. In fast speed
## only wind and sea are left, and from high up it's those and the birds.

const AllAround := preload("res://client/all_around.gd")
const Beast := preload("res://client/beast.gd")
const Person := preload("res://client/person.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const SmallLife := preload("res://client/look/small_life.gd")
const SoundFiles := preload("res://client/sound_files.gd")
const ViewModel := preload("res://client/view_model.gd")

const NATURE := "Nature"
const VILLAGE := "Village"
const MUSIC := "Music"
const BUSES: Array[String] = [NATURE, VILLAGE, MUSIC]
## What comes from behind a house, and from the quarry, goes through one of these on its way.
const BEHIND := " behind a house"
const ECHO := " with an echo"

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
const QUARRY := "quarry"
const WORKSHOP := "workshop"
## What goes on ringing after a blow is a sound of its own, so that they combine.
const RINGS := "_ring"
## So many blows and birds at once, and how far away one hears them, in metres.
const VOICES := 10
const HEARS := 42.0
const UNIT := 7.0
const BIRD_HEARS := 60.0
## No sound is twice the same: its pitch is off by up to this share.
const UNEVEN := 0.07
## No blow is as strong as the one before: the weakest is so much softer, in decibels.
const WEAKER := -6.0
## From far away the high part of a sound gets lost, and what's behind a house is muffled.
const CLOSE_PITCH := 12000.0
const FAR_PITCH := 1800.0
const MUFFLED_PITCH := 850.0
const MUFFLED := -4.0
## What's this high hides a sound, in metres.
const HIDES_FROM := 1.6

## Somebody says something in a tree every so many seconds, and often another one answers.
const BIRD_EVERY := Vector2(2.5, 9.0)
const BIRD := "bird"
const SELDOM := 5.0  # at night, so much longer in between
const BIRD_NEAR := 32.0
## An animal that isn't far says something every so many seconds, by what it is.
const ANIMAL := "animal_"
const ANIMAL_EVERY := Vector2(5.0, 17.0)
const ANIMAL_NEAR := 30.0
const ANIMAL_SOFTER := -5.0
## At night only this one is awake.
const WATCHES := "dog"
const BIRD_UP := 4.0
const BIRD_SOFTER := -8.0
const ANSWERS := 0.55
const ANSWERS_IN := Vector2(0.7, 2.2)
const ANSWERS_FROM := 6.0
## A single wave runs up the beach every so many seconds, near whoever is at the shore.
const STORM := "storm"
const WAVE := "sea_wave"
const WAVE_EVERY := Vector2(3.5, 9.0)
const WAVE_REACH := 30.0
const WAVE_ASIDE := 12.0
const WAVE_HEARS := 45.0
## Thunder is at its loudest up to so many metres away, and only a roll from the second on.
const THUNDER := "thunder_far"
const THUNDER_CLOSE := "thunder_near"
const CLOSE_THUNDER := Vector2(20.0, 90.0)
## In a storm it thunders every so many seconds, from anywhere. For this share of the times it's
## close by, if there's a sound for that.
const THUNDER_EVERY := Vector2(11.0, 34.0)
const THUNDER_IS_CLOSE := 0.35
const THUNDER_AWAY := Vector2(13.0, 24.0)

## Everything that's drawn for a place, by its id. Whatever is behind one of them is muffled.
var shapes := {}
## Dictionaries of the animals that are drawn, as Beast.
var herds := []

var _random := RandomNumberGenerator.new()
var _files := SoundFiles.new(_random)
var _around := AllAround.new(NATURE, _files, _random)
var _voices: Array[AudioStreamPlayer3D] = []
var _moments := {}  # villager id -> [movement, where in it they were]
var _blow_times := {}  # movement -> when it strikes, as shares of its time
var _bird_in := BIRD_EVERY.x
var _answer_in := INF
var _sang := Vector2.ZERO  # where the last bird was
var _wave_in := WAVE_EVERY.x
var _animal_in := ANIMAL_EVERY.x
var _thunder_in := THUNDER_EVERY.x
var _model: ViewModel


func _init(all_shapes := {}, all_herds := []) -> void:
	shapes = all_shapes
	herds = all_herds
	make_buses()
	add_child(_around)
	for i in VOICES:
		var voice := AudioStreamPlayer3D.new()
		voice.unit_size = UNIT
		voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		_voices.append(voice)
		add_child(voice)


## Nothing goes on sounding once the app is put away.
func _exit_tree() -> void:
	for voice in _voices:
		voice.stop()
		voice.stream = null
	_around.stop()
	_files.clear()


## Whoever comes first, the sounds or the sliders, makes them.
static func make_buses() -> void:
	for bus in BUSES:
		_make_bus(bus, "Master", null)
	for bus: String in [NATURE, VILLAGE]:
		var muffles := AudioEffectLowPassFilter.new()
		muffles.cutoff_hz = MUFFLED_PITCH
		_make_bus(bus + BEHIND, bus, muffles)
	var echo := AudioEffectDelay.new()
	echo.tap1_delay_ms = 310.0
	echo.tap1_level_db = -15.0
	echo.tap1_pan = 0.3
	echo.tap2_delay_ms = 540.0
	echo.tap2_level_db = -22.0
	echo.tap2_pan = -0.3
	_make_bus(VILLAGE + ECHO, VILLAGE, echo)


static func _make_bus(bus: String, to: String, effect: AudioEffect) -> void:
	if AudioServer.get_bus_index(bus) >= 0:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, bus)
	AudioServer.set_bus_send(i, to)
	if effect != null:
		AudioServer.add_bus_effect(i, effect)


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
	_model = model
	_around.go(delta, model, look, camera, trees, shapes)
	if model.is_fast():
		_moments.clear()
		_answer_in = INF
		return
	for blow: Array in _blows(camera, bodies, delta):
		_strike(blow[1], blow[2], blow[3], camera)
	_bird_in -= delta
	_answer_in -= delta
	if _bird_in <= 0.0:
		_bird_in = _random.randf_range(BIRD_EVERY.x, BIRD_EVERY.y)
		if time_of(model.hour()) == "night":
			_bird_in *= SELDOM
		if _sing(model, camera, trees.call()) and _random.randf() < ANSWERS:
			_answer_in = _random.randf_range(ANSWERS_IN.x, ANSWERS_IN.y)
	elif _answer_in <= 0.0:
		_answer_in = INF
		var from := _sang
		_sing(
			model,
			camera,
			trees.call().filter(
				func(at: Vector2) -> bool: return at.distance_to(from) > ANSWERS_FROM
			)
		)
	_animal_in -= delta
	if _animal_in <= 0.0:
		_animal_in = _random.randf_range(ANIMAL_EVERY.x, ANIMAL_EVERY.y)
		if time_of(model.hour()) == "night":
			_animal_in *= SELDOM
		_call_out(model, camera)
	_wave_in -= delta
	if _wave_in <= 0.0:
		_wave_in = _random.randf_range(WAVE_EVERY.x, WAVE_EVERY.y)
		_roll_in(model, camera)
	if model.weather.get("kind", "") == STORM and model.date()["season"] != "winter":
		_thunder_in -= delta
		if _thunder_in <= 0.0:
			_thunder_in = _random.randf_range(THUNDER_EVERY.x, THUNDER_EVERY.y)
			_thunder_somewhere(camera)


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


## Who strikes in this frame and is near enough to be heard: [how far, the sound, where, on which
## bus], the nearest first. Whoever works behind the camera isn't animated, but one hears them all
## the same: for them the time goes on here.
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
			var share: float = delta * person.tempo / person.move_data(word)["seconds"]
			now = fposmod(before[1] + share, 1.0)
		_moments[id] = [word, now]
		var far := person.position.distance_to(camera)
		if far > HEARS or before.is_empty() or before[0] != word:
			continue
		if word not in _blow_times:
			_blow_times[word] = TIMES.get(word, blow_times(person.move_data(word)))
		for time: float in _blow_times[word]:
			if has_passed(time, before[1], now):
				var place: String = _model.villagers[id].place if _model != null else ""
				var bus := VILLAGE + ECHO if place.begins_with(QUARRY) else VILLAGE
				found.append([far, _sound_of(word, place), person.position + Vector3.UP * 0.6, bus])
	found.sort_custom(func(one: Array, other: Array) -> bool: return one[0] < other[0])
	return found


## The sound of a blow, by what it falls on.
func _sound_of(word: String, where: String) -> String:
	if word == "dig" and where == CLAY_PIT:
		return "spade"
	if word == "craft" and _files.has("anvil"):
		for place: Dictionary in _model.places if _model != null else []:
			if place["id"] == where and place.get("building", "") == WORKSHOP:
				return "anvil"
	return BLOWS[word]


## A blow, stronger or weaker, and what rings after it.
func _strike(sound: String, where: Vector3, bus: String, camera: Vector3) -> void:
	var strong := _random.randf()
	var through := _way_of(bus, where, camera)
	# A weak one is a little duller too.
	_say(sound, where, through, HEARS, lerpf(WEAKER, 0.0, strong), lerpf(0.96, 1.0, strong))
	if _files.has(sound + RINGS):
		_say(sound + RINGS, where, through, HEARS, lerpf(2.0 * WEAKER, 0.0, strong))


## The bus for something that is or isn't behind a house.
func _way_of(bus: String, where: Vector3, camera: Vector3) -> String:
	var plain := bus.trim_suffix(ECHO)
	return plain + BEHIND if is_behind_a_house(where, camera) else bus


func is_behind_a_house(where: Vector3, camera: Vector3) -> bool:
	for shape: Node3D in shapes.values():
		var house := shape as PlacedModel
		if house == null or AllAround.WALLS not in house.parts():
			continue
		# Its walls are as wide as its foundation, and as high as the whole house.
		var room := house.walls()
		room.end.y = house.size().end.y
		var box := house.transform * room
		# Nobody is behind the house that they're in.
		if box.size.y >= HIDES_FROM and not box.has_point(where):
			if box.intersects_segment(where, camera) != null:
				return true
	return false


## A bird in a tree that isn't far, while birds are out. At night only those that belong to it.
func _sing(model: ViewModel, camera: Vector3, trees: Array) -> bool:
	var weather: String = model.weather.get("kind", "clear")
	var season: String = model.date()["season"]
	var kinds := _files.kinds(BIRD, season, time_of(model.hour()))
	if SmallLife.who(season, model.hour() * 60.0, weather)["birds"] == 0.0:
		kinds = kinds.filter(func(kind: String) -> bool: return "night" in kind.split("_"))
	var here := Vector2(camera.x, camera.z)
	var near := trees.filter(func(at: Vector2) -> bool: return at.distance_to(here) < BIRD_NEAR)
	if near.is_empty() or kinds.is_empty():
		return false
	_sang = near[_random.randi() % near.size()]
	var where := model.on_ground(_sang) + Vector3.UP * BIRD_UP
	var stream := _files.pick_from(BIRD, kinds)
	_play(stream, where, _way_of(NATURE, where, camera), BIRD_HEARS, BIRD_SOFTER)
	return true


## One of the animals close by, whichever kinds there are sounds for.
func _call_out(model: ViewModel, camera: Vector3) -> void:
	var is_night := time_of(model.hour()) == "night"
	var near := []
	for herd: Dictionary in herds:
		for beast: Beast in herd.values():
			var is_awake := not is_night or beast.kind == WATCHES
			if is_awake and beast.visible and _files.has(ANIMAL + beast.kind):
				if beast.feet().distance_to(camera) < ANIMAL_NEAR:
					near.append(beast)
	if near.is_empty():
		return
	var who: Beast = near[_random.randi() % near.size()]
	var where := who.feet() + Vector3.UP * 0.4
	_say(ANIMAL + who.kind, where, _way_of(NATURE, where, camera), HEARS, ANIMAL_SOFTER)


static func time_of(hour: float) -> String:
	if hour < 4.0 or hour >= 21.0:
		return "night"
	return "dawn" if hour < 8.0 else "day" if hour < 18.0 else "evening"


## A wave on the beach, on the side where he is and a little to the left or the right.
func _roll_in(model: ViewModel, camera: Vector3) -> void:
	var here := Vector2(camera.x, camera.z)
	if model.island_radius - here.length() > WAVE_REACH or here.is_zero_approx():
		return
	var aside := _random.randf_range(-WAVE_ASIDE, WAVE_ASIDE) / model.island_radius
	var where := here.normalized().rotated(aside) * model.island_radius
	var strong := _random.randf()
	_say(WAVE, Vector3(where.x, 0.0, where.y), NATURE, WAVE_HEARS, lerpf(WEAKER, 0.0, strong))


## Plays a sound there, if there is one and one of the voices is free. Whoever comes last is left
## out, because the nearest have come first.
func _say(
	sound: String, where: Vector3, bus: String, hears: float, louder := 0.0, faster := 1.0
) -> void:
	if _voices.any(func(voice: AudioStreamPlayer3D) -> bool: return not voice.playing):
		_play(_files.pick(sound), where, bus, hears, louder, faster)


func _play(
	stream: AudioStream, where: Vector3, bus: String, hears: float, louder := 0.0, faster := 1.0
) -> void:
	for voice in _voices:
		if voice.playing or stream == null:
			continue
		var far := clampf(where.distance_to(_listener()) / hears, 0.0, 1.0)
		voice.stream = stream
		voice.bus = bus
		voice.max_distance = hears
		voice.attenuation_filter_cutoff_hz = lerpf(CLOSE_PITCH, FAR_PITCH, sqrt(far))
		voice.volume_db = louder + (MUFFLED if bus.ends_with(BEHIND) else 0.0)
		voice.pitch_scale = _random.randf_range(1.0 - UNEVEN, 1.0 + UNEVEN) * faster
		voice.position = where
		voice.play()
		return


func _listener() -> Vector3:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	return camera.global_position if camera != null else Vector3.ZERO


## Nobody knows where the lightning is, so it comes from anywhere around.
func _thunder_somewhere(camera: Vector3) -> void:
	var is_close := _random.randf() < THUNDER_IS_CLOSE and _files.has(THUNDER_CLOSE)
	var way := Vector3.BACK.rotated(Vector3.UP, _random.randf() * TAU)
	var away := THUNDER_AWAY.x if is_close else THUNDER_AWAY.y
	_say(THUNDER_CLOSE if is_close else THUNDER, camera + way * away, NATURE, BIRD_HEARS)


## Something that happens once, like a tool that breaks. It's quiet until there's a file for it.
func play_at(sound: String, where: Vector3) -> void:
	_say(sound, where, _way_of(VILLAGE, where, _listener()), HEARS)


## His own lightning has struck there. It comes from the right side, and over the whole island:
## loud and short close by, and only the roll from far away.
func thunder(where: Vector3, camera: Vector3) -> void:
	var far := camera.distance_to(where)
	var close := 1.0 - smoothstep(CLOSE_THUNDER.x, CLOSE_THUNDER.y, far)
	var from := camera + camera.direction_to(where) * minf(far, UNIT)
	_say(THUNDER, from, NATURE, BIRD_HEARS, lerpf(-9.0, 4.0, close), lerpf(1.0, 1.35, close))
