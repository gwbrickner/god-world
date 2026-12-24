extends Node3D
## The light of the island: which season, hour and weather it is, as one look from the look
## test's Mood. The hours between night, dawn, noon and dusk are blends of their looks, and so
## are the days when one season turns into the next. What's shown always follows softly, so
## nothing jumps, whatever the sim sends.

## Something about the light, the season or the weather has changed.
signal changed(look: Dictionary)

const Materials := preload("res://client/look/materials.gd")
const Mood := preload("res://client/look/mood.gd")
const ViewModel := preload("res://client/view_model.gd")
const WeatherFall := preload("res://client/look/weather_fall.gd")

## Hours of the day and the look they have. At dawn it's the look of dusk, with the sun on the
## other side. It's all dark when the sim lights the lamps.
const HOURS := [
	[0.0, "night"],
	[4.5, "night"],
	[6.2, "dusk"],
	[8.0, "noon"],
	[17.0, "noon"],
	[19.6, "dusk"],
	[21.5, "night"],
	[24.0, "night"]
]
## Where the sun stands in the morning and in the evening: it goes round between them.
const SUNRISE := 5.0
const SUNSET := 20.0
const TURN_AT_SUNRISE := 122.0
const TURN_AT_SUNSET := 58.0

## A season turns into the next one from the last day of it to the end of the first new one.
const DAYS_PER_SEASON := 10

## The sim's weather in the words of the look test, and how much of it. A drought is a clear sky
## over yellow grass.
const WEATHERS := {
	"clear": ["clear", 0.0],
	"cloudy": ["rain", 0.45],
	"rain": ["rain", 1.0],
	"storm": ["storm", 1.0],
	"snow": ["rain", 0.8],
	"drought": ["clear", 0.0],
}
## What the weather leaves behind: how many game minutes of rain fill the puddles and how many
## they take to dry, and the same for grass in a drought.
const FILLS_IN := 45.0
const DRIES_IN := 420.0
const PARCHES_IN := 1440.0
const GREENS_IN := 960.0
## A storm breaks branches, and so long they lie about.
const BREAKS_IN := 60.0
const CLEARED_IN := 4320.0
## How far the clouds in the sky go in a second, in degrees, and how dark their shadows are.
const CLOUDS_GO := 0.10
const CLOUD_SHADE := 0.45

const FALLS := ["rain", "storm", "snow"]
const DRY := ["cloudy", "clear", "drought"]

## How long the light takes for most of the way to a new look, and how often it's worked out,
## in seconds.
const FOLLOWS_IN := 1.6
## While his clouds gather or part, the land gets dark or light as slowly as the sky.
const FOLLOWS_CLOUDS_IN := 4.0
## The weather he asked for comes within so many game minutes.
const HIS_WEATHER_IN := 180
const EVERY := 0.1
## Anything smaller than this can't be seen.
const SAME := 0.0015
## Above this many game minutes a second days would flash by, and it stays noon.
const FASTEST := 60.0

## What's shown right now, as in Mood.look().
var look := {}

## Water on the paths and yellow grass, from 0 to 1.
var puddles := 0.0
var parched := 0.0
## How many of the branches that a storm can break lie on the ground.
var branches := 0.0

var _model: ViewModel
var _mood := Mood.new()
var _sun: DirectionalLight3D
var _fall := WeatherFall.new()
var _materials: Materials
var _looks := {}  # season, weather and hour -> their look
var _wait := 0.0
var _kind := ""  # the weather of the last snapshot, or "" before the first one
var _his_until := -1  # new weather up to this tick is his
var _clouds_for := 0.0  # seconds that his clouds go on moving
var _tick := -1
var _cloud_turn := 0.0


func _init(model: ViewModel) -> void:
	_model = model
	add_child(_mood)
	add_child(_fall)


## The materials follow the season from now on.
func use_materials(materials: Materials) -> void:
	_materials = materials
	_looks.clear()
	if not look.is_empty():
		_show()


func _process(delta: float) -> void:
	_cloud_turn = fmod(_cloud_turn + delta * CLOUDS_GO * _strength("clouds"), 360.0)
	RenderingServer.global_shader_parameter_set("cloud_turn", _cloud_turn)
	_clouds_for -= delta
	_show_powers()
	_leave_behind()
	_wait += delta
	if _wait < EVERY and not look.is_empty():
		return
	var target := wanted()
	var share := 1.0 if look.is_empty() else 1.0 - exp(-_wait / _follows_in())
	_wait = 0.0
	if not look.is_empty() and _is_same(look, target):
		return
	look = target if share == 1.0 else _mixed(look, target, share)
	_show()


## The sun, or the moon at night.
func sun() -> DirectionalLight3D:
	if _sun == null:
		_sun = _mood.find_children("*", "DirectionalLight3D", false, false)[0]
	return _sun


## What lights the island, for a bolt that darkens it for a moment.
func mood() -> Mood:
	return _mood


## Goes to the look of right now at once, as when the app starts.
func skip() -> void:
	look = {}
	_tick = -1
	_kind = ""
	_process(0.0)


## The look of the season, hour and weather that the sim has.
func wanted() -> Dictionary:
	var date := _model.date()
	var seasons: Array[String] = Mood.SEASONS
	var season: String = date["season"]
	var hour := 12.0 if _model.minutes_per_second() > FASTEST else _model.hour()
	var now := _at(season, hour)
	# Halfway at midnight between the last day and the first one.
	var into: float = date["day"] - 1.0 + hour / 24.0
	var at := seasons.find(season)
	if into < 1.0 and not date["is_first"]:
		now = _mixed(_at(seasons[at - 1], hour), now, 0.5 + into / 2.0)
	elif into > DAYS_PER_SEASON - 1:
		now = _mixed(now, _at(seasons[(at + 1) % 4], hour), (into - DAYS_PER_SEASON + 1) / 2.0)
	now["parched"] = parched
	now["branches"] = branches
	return now


func _at(season: String, hour: float) -> Dictionary:
	var next := 1
	while HOURS[next][0] < hour and next < HOURS.size() - 1:
		next += 1
	var from: Array = HOURS[next - 1]
	var to: Array = HOURS[next]
	var share := smoothstep(from[0], to[0], hour)
	var now := _mixed(_weather_look(season, from[1]), _weather_look(season, to[1]), share)
	if hour > SUNRISE and hour < SUNSET:
		var gone := (hour - SUNRISE) / (SUNSET - SUNRISE)
		now["sun_turn"] = lerpf(TURN_AT_SUNRISE, TURN_AT_SUNSET, gone)
	return now


## He has just asked for other weather. Only his gathers from the horizon, so that whoever
## watches the sky can tell.
func expect_his_weather() -> void:
	_his_until = _model.tick + HIS_WEATHER_IN


func _follows_in() -> float:
	return FOLLOWS_CLOUDS_IN if _clouds_for > 0.0 else FOLLOWS_IN


## The omen is there as long as the sim says so, and clouds gather or part when his weather comes.
func _show_powers() -> void:
	_mood.show_omen(_model.has_omen and not _model.is_fast())
	var kind: String = _model.weather.get("kind", "")
	if kind == _kind:
		return
	var before := _kind
	_kind = kind
	if before.is_empty() or _model.tick > _his_until or _model.is_fast():
		return
	if kind in FALLS and before not in FALLS:
		_mood.gather()
	elif kind == "clear":
		_mood.part()
	else:
		return  # a storm that calms down is a small change, and there may be more to come
	_clouds_for = Mood.CLOUD_SECONDS
	_his_until = -1


## Rain fills puddles that dry up, and a drought turns the grass. When the app starts, nobody
## knows how long it has rained, so it's all there at once.
func _leave_behind() -> void:
	if _model.tick == _tick:
		return
	var kind: String = _model.weather.get("kind", "clear")
	var minutes := INF if _tick < 0 or _model.tick < _tick else float(_model.tick - _tick)
	_tick = _model.tick
	var is_wet: bool = kind in ["rain", "storm"] and _model.date()["season"] != "winter"
	puddles = move_toward(puddles, float(is_wet), minutes / (FILLS_IN if is_wet else DRIES_IN))
	var is_dry := kind == "drought"
	parched = move_toward(parched, float(is_dry), minutes / (PARCHES_IN if is_dry else GREENS_IN))
	var is_storm := kind == "storm"
	var broken := minutes / (BREAKS_IN if is_storm else CLEARED_IN)
	branches = move_toward(branches, float(is_storm), broken)
	if _materials != null:
		_materials.leave_behind(puddles, parched)


func _weather_look(season: String, time: String) -> Dictionary:
	var kind: String = _model.weather.get("kind", "clear")
	if kind not in WEATHERS:
		kind = "clear"  # a newer sim's
	var weather: Array = WEATHERS[kind]
	var key := "%s %s %s" % [season, kind, time]
	if key not in _looks:
		var dry := Mood.look(season, "clear", time)
		var now := _mixed(dry, Mood.look(season, weather[0], time), weather[1])
		var falls: float = _strength("rain") * (now["rain"] + now["snowfall"])
		if kind in DRY:
			falls = 0.0
		var is_snow: bool = kind == "snow" or season == "winter"
		now["rain"] = 0.0 if is_snow else falls
		now["snowfall"] = falls if is_snow else 0.0
		now["petals"] *= _strength("petals")
		now["wind"] *= _strength("wind")
		_looks[key] = now
	return _looks[key]


func _show() -> void:
	_mood.show_only(look)
	var clear: float = (1.0 - look["overcast"]) * (1.0 - look["stars"]) * (1.0 - look["snow"] * 0.5)
	var shade: float = look.get("clouds_dark", CLOUD_SHADE) * clear * _strength("clouds")
	RenderingServer.global_shader_parameter_set("cloud_shade", shade)
	if _materials != null:
		_materials.palette.use_season(look)
		_materials.paints.recolor()
		_materials.color_ground()
		_fall.show_look(look, _materials.palette)
	changed.emit(look)


func _strength(effect: String) -> float:
	return _materials.strength(effect) if _materials != null else 1.0


static func _mixed(from: Dictionary, to: Dictionary, share: float) -> Dictionary:
	var now := {}
	for key: String in to:
		now[key] = lerp(from[key], to[key], share)
	return now


static func _is_same(one: Dictionary, other: Dictionary) -> bool:
	for key: String in other:
		var here: Variant = one[key]
		if here is Color:
			var off: Color = here - other[key]
			if maxf(absf(off.r), maxf(absf(off.g), absf(off.b))) > SAME:
				return false
		elif absf(here - other[key]) > SAME * maxf(absf(other[key]), 1.0):
			return false
	return true
