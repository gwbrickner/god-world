extends Node
## Something that goes on and on, like wind or the sea (#529). It isn't a loop: before one file ends
## the next one comes in softly, or the same one from somewhere else in it and a little faster or
## slower. And it gets louder and softer by itself. So no moment comes back, also with one file.

const SoundFiles := preload("res://client/sound_files.gd")

const SILENT := -60.0
## How long one goes over into the next, in seconds.
const OVER := 3.0
## A file begins up to this share of itself later, and is this much faster or slower.
const LATER := 0.4
const UNEVEN := 0.06
## By itself it's up to so many decibels louder or softer, with a new goal every so many seconds.
const SWELLS_EVERY := Vector2(5.0, 14.0)
## How fast it follows what's around, in decibels a second.
const FOLLOWS := 12.0

var sound: String
var loudness := SILENT  # without its swelling, in decibels

var _files: SoundFiles
var _random: RandomNumberGenerator
var _swells: float
var _players: Array[AudioStreamPlayer] = []
var _now := 0  # which of the two came in last
var _gone := 0.0  # since then, in seconds
var _lasts := 0.0
var _swell := 0.0
var _swell_goal := 0.0
var _swell_in := 0.0


func _init(
	name_of_it: String, bus: String, swells: float, files: SoundFiles, random: RandomNumberGenerator
) -> void:
	sound = name_of_it
	_swells = swells
	_files = files
	_random = random
	for i in 2:
		var player := AudioStreamPlayer.new()
		player.bus = bus
		player.volume_db = SILENT
		_players.append(player)
		add_child(player)


func go(delta: float, goal: float) -> void:
	loudness = move_toward(loudness, goal, FOLLOWS * delta)
	if loudness <= SILENT:
		stop()
		return
	_gone += delta
	if _gone >= _lasts - OVER:
		_begin()
	_swell_in -= delta
	if _swell_in <= 0.0:
		_swell_in = _random.randf_range(SWELLS_EVERY.x, SWELLS_EVERY.y)
		_swell_goal = _random.randf_range(-_swells, _swells)
	_swell = move_toward(_swell, _swell_goal, _swells * delta / SWELLS_EVERY.x)
	# Noise needs the root, or it's quieter in the middle.
	var share := clampf(_gone / OVER, 0.0, 1.0)
	_players[_now].volume_db = loudness + _swell + linear_to_db(sqrt(maxf(share, 0.0001)))
	_players[1 - _now].volume_db = loudness + _swell + linear_to_db(sqrt(maxf(1.0 - share, 0.0001)))
	if share >= 1.0:
		_players[1 - _now].stop()


func has_files() -> bool:
	return _files.has(sound)


func is_playing() -> bool:
	return _lasts > 0.0


func stop() -> void:
	_lasts = 0.0
	_gone = 0.0
	for player in _players:
		player.stop()
		player.stream = null


func _begin() -> void:
	var stream := _files.pick(sound)
	if stream == null:
		return
	_now = 1 - _now
	var pace := _random.randf_range(1.0 - UNEVEN, 1.0 + UNEVEN)
	var from := _random.randf_range(0.0, LATER) * stream.get_length()
	_gone = 0.0
	_lasts = maxf((stream.get_length() - from) / pace, 2.0 * OVER)
	_players[_now].stream = stream
	_players[_now].pitch_scale = pace
	_players[_now].play(from)
