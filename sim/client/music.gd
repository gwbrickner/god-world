extends Node
## Calm music for most of the time (#531): a piece that fits the hour, then a minute or two of only
## nature, and then another one. Graeson picked all of them. It goes away softly for a big moment,
## in a storm and in fast speed, and it's quieter while he talks with somebody.

const Sounds := preload("res://client/sounds.gd")
const ViewModel := preload("res://client/view_model.gd")

const FOLDER := "res://music/"
const DAY := "day"
const EVENING := "evening"
const NIGHT := "night"
const WINTER := "winter"
## When each one fits, lead's guess. What's for the winter comes first then, at any hour.
const PIECES := {
	"another_august": DAY,
	"the_old_tower_inn": DAY,
	"the_bards_tale": DAY,
	"calm_relax_1": DAY,
	"a_new_town": EVENING,
	"just_you_and_me": EVENING,
	"serenade": EVENING,
	"calm_piano_1": EVENING,
	"calm_track": NIGHT,
	"calm_ambient_1": NIGHT,
	"calm_ambient_3": NIGHT,
	"happy_lullaby": NIGHT,
	"november_snow": WINTER,
}
const DAY_FROM := 6.0
const EVENING_FROM := 18.0
const NIGHT_FROM := 21.5
## In seconds: only nature before the first one, and between two.
const FIRST := Vector2(6.0, 15.0)
const PAUSE := Vector2(60.0, 120.0)
## The same one doesn't come again within this, if there's another.
const AGAIN := 3600.0
## How long it takes to go away or to get quieter.
const FADES := 4.0
const WHILE_TALKING := 0.35
const STORM := "storm"
## A wedding and what leads up to it, in game minutes.
const BEFORE_A_WEDDING := 15

var player := AudioStreamPlayer.new()
## What plays now, or "".
var piece := ""

var _random := RandomNumberGenerator.new()
var _time := 0.0
var _next_in := 0.0
var _gone := 0.0  # of this piece, in seconds
var _length := 0.0
var _loud := 0.0  # from 0 to 1, by now
var _played := {}  # piece -> when it began last
var _visit := -1


func _init() -> void:
	Sounds.make_buses()
	player.bus = Sounds.MUSIC
	add_child(player)


func _exit_tree() -> void:
	player.stop()
	player.stream = null


## Once a frame.
func go(delta: float, model: ViewModel) -> void:
	_time += delta
	if model.tick < 0:
		return
	if _visit < 0:
		_next_in = _random.randf_range(FIRST.x, FIRST.y)
	_visit = model.visit
	var may_play := is_time(model)
	if piece.is_empty():
		_next_in -= delta
		if _next_in <= 0.0 and may_play:
			_begin(choose(model))
		return
	_gone += delta
	var goal := 0.0 if not may_play else WHILE_TALKING if _is_talking(model) else 1.0
	_loud = move_toward(_loud, goal, delta / FADES)
	player.volume_db = linear_to_db(maxf(_loud, 0.0001))
	if _gone >= _length or _loud == 0.0 and not may_play:
		_end()


## None while something sad or loud happens, or while days fly by.
static func is_time(model: ViewModel) -> bool:
	if model.is_fast() or model.weather.get("kind", "") == STORM:
		return false
	var is_sad := not (
		model.funeral.is_empty() and model.farewell.is_empty() and model.lantern_boats.is_empty()
	)
	var begins: float = model.wedding.get("start_tick", INF)
	return not is_sad and model.tick < begins - BEFORE_A_WEDDING


static func _is_talking(model: ViewModel) -> bool:
	return not model.chat.is_empty() and "ended" not in model.chat


static func part_of_day(hour: float) -> String:
	if hour >= NIGHT_FROM or hour < DAY_FROM:
		return NIGHT
	return EVENING if hour >= EVENING_FROM else DAY


## One that fits and hasn't been played for the longest time, by chance among those that haven't
## been for an hour. Only when all that fit have been, one of the others.
func choose(model: ViewModel) -> String:
	var fits := of_the_time(PIECES, part_of_day(model.hour()))
	if model.date()["season"] == WINTER:
		var for_winter := of_the_time(PIECES, WINTER).filter(_is_rested)
		if not for_winter.is_empty():
			return _one_of(for_winter)
		fits += of_the_time(PIECES, WINTER)
	for from: Array in [fits, PIECES.keys()]:
		var rested := from.filter(_is_rested)
		if not rested.is_empty():
			return _one_of(rested)
	var all := PIECES.keys()
	all.sort_custom(func(a: String, b: String) -> bool: return _played[a] < _played[b])
	return all[0]


static func of_the_time(pieces: Dictionary, time: String) -> Array:
	return pieces.keys().filter(func(one: String) -> bool: return pieces[one] == time)


func _is_rested(one: String) -> bool:
	return _time - _played.get(one, -INF) >= AGAIN


func _one_of(some: Array) -> String:
	return some[_random.randi() % some.size()]


func _begin(chosen: String) -> void:
	_played[chosen] = _time
	var path := FOLDER + chosen + ".ogg"
	var stream: AudioStream = load(path) if ResourceLoader.exists(path) else null
	if stream == null:
		_next_in = PAUSE.x  # the project was never imported, and then it's quiet
		return
	piece = chosen
	_gone = 0.0
	_loud = 1.0  # each begins softly by itself
	_length = stream.get_length()
	player.stream = stream
	player.volume_db = 0.0
	player.play()


func _end() -> void:
	player.stop()
	player.stream = null
	piece = ""
	_next_in = _random.randf_range(PAUSE.x, PAUSE.y)
