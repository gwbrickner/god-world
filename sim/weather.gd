extends RefCounted
## The weather over the island (#344, decision 0046): one at a time, for everyone. It's a row of
## spells, each with a kind and an end, that always reaches at least a day ahead. So a storm is
## known a day before it comes. Everything is rolled from the world's seed. Some summers are dry
## ones: no rain for so long that it becomes a drought. The numbers are `weather` in the config.

const Ageing := preload("res://ageing.gd")

const CLEAR := "clear"
const CLOUDY := "cloudy"
const RAIN := "rain"
const STORM := "storm"
const SNOW := "snow"
const DROUGHT := "drought"
const WET := [RAIN, STORM, SNOW]

const NATURE := "nature"
const GOD := "god"
const WINTER := 4
const MINUTES_PER_HOUR := 60
const MINUTES_PER_DAY := 1440
const DAYS_PER_YEAR := 40

## The hour it's warmest.
const WARMEST := 14

## This much rain in a day is enough for the fields to notice.
const RAINY_DAY := 120

const WORDS := {
	CLEAR: "clear",
	CLOUDY: "cloudy",
	RAIN: "rain",
	STORM: "a storm",
	SNOW: "snow",
	DROUGHT: "dry and hot, and it hasn't rained for a long time",
}

var is_on := true

## {kind, until, cause}, the one now first. `until` is the first tick after it.
var _spells: Array[Dictionary] = []
var _made := 0  # how many there have been, for the rolls
var _last_wet := 0  # the last tick with rain, a storm or snow
var _is_dry := false  # people have noticed
var _is_drought := false
var _storm_told := 0  # the start of the last storm they saw coming
var _today := {}  # minutes of each kind since midnight
var _yesterday := {}
var _was_drought_yesterday := false

var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["weather"]
	is_on = _rules["on"]


## Once a tick, before anything that reads it.
func step(world: RefCounted) -> void:
	if not is_on:
		return
	if world.calendar.minute_of_day(world.tick) == 0:
		_yesterday = _today
		_today = {}
		_was_drought_yesterday = _is_drought
	if _spells.is_empty():
		_begin(world)
	var before: String = _spells[0]["kind"]
	while _spells[0]["until"] <= world.tick:
		_spells.pop_front()
		_look_ahead(world)
	_look_ahead(world)
	var now: String = _spells[0]["kind"]
	_today[now] = _today.get(now, 0) + 1
	if now == STORM and before != STORM:
		_tell("storm", "A storm came over the island", world)
	_watch_the_rain(now, world)
	_see_a_storm_coming(world)


## A world starts with some calm days.
func _begin(world: RefCounted) -> void:
	_last_wet = world.tick
	var days := int(_rules["calm_days"])
	var until: int = world.tick + days * MINUTES_PER_DAY
	_spells.append({"kind": CLEAR, "until": until, "cause": NATURE})


func _look_ahead(world: RefCounted) -> void:
	while _spells.is_empty() or _spells[-1]["until"] <= world.tick + MINUTES_PER_DAY:
		var from: int = world.tick if _spells.is_empty() else _spells[-1]["until"]
		_made += 1
		var kind := _roll_kind(from, world)
		var hours: Array = _rules["hours"][kind]
		var share := Ageing.roll("weather", "hours %d" % _made, world)
		var length := roundi(lerpf(hours[0], hours[1], share)) * MINUTES_PER_HOUR
		_spells.append({"kind": kind, "until": from + length, "cause": NATURE})


func _roll_kind(at: int, world: RefCounted) -> String:
	var weights: Dictionary = _rules["weights"][world.calendar.season_name(at)].duplicate()
	if not _rules["storms"]:
		weights.erase(STORM)
	if _is_in_dry_spell(at, world):
		for kind: String in WET:
			weights.erase(kind)
	var sum := 0.0
	for kind: String in weights:
		sum += weights[kind]
	var left := Ageing.roll("weather", "kind %d" % _made, world) * sum
	for kind: String in weights:
		left -= weights[kind]
		if left < 0.0:
			return kind
	return CLEAR


## Some summers have one, and never two in a row. It starts in late spring or early summer.
func _is_in_dry_spell(at: int, world: RefCounted) -> bool:
	if not _rules["droughts"]:
		return false
	var year: int = world.calendar.year(at)
	if not _is_dry_year(year, world) or _is_dry_year(year - 1, world):
		return false
	var days: Array = _rules["dry_days"]
	var length := lerpf(days[0], days[1], Ageing.roll("weather", "dry days %d" % year, world))
	var first := 6.0 + 6.0 * Ageing.roll("weather", "dry from %d" % year, world)
	var day: float = world.calendar.days_elapsed(at) % DAYS_PER_YEAR
	return day >= first and day < first + length


func _is_dry_year(year: int, world: RefCounted) -> bool:
	return Ageing.roll("weather", "dry summer %d" % year, world) < _rules["dry_summer_chance"]


func _watch_the_rain(now: String, world: RefCounted) -> void:
	if now in WET:
		_last_wet = world.tick
		if _is_drought:
			_tell("rain_again", "It rained again, and the drought is over", world)
		_is_dry = false
		_is_drought = false
		return
	if world.calendar.season(world.tick) == WINTER:  # nothing grows, so nobody waits for rain
		_last_wet = world.tick
		_is_dry = false
		_is_drought = false
	if not _rules["droughts"]:
		return
	var days: float = (world.tick - _last_wet) / float(MINUTES_PER_DAY)
	if not _is_dry and days >= _rules["noticed_after_days"]:
		_is_dry = true
		_tell("dry", "It hasn't rained for %d days" % floori(days), world)
	if not _is_drought and days >= _rules["drought_after_days"]:
		_is_drought = true
		_tell("drought", "There's a drought: the ground is hard and the crops suffer", world)


func _see_a_storm_coming(world: RefCounted) -> void:
	var from := _next_storm()
	if from > 0 and from != _storm_told and from - world.tick <= MINUTES_PER_DAY:
		_storm_told = from
		_tell("storm_coming", "Dark clouds far out: a storm is coming", world)


## When the next storm begins, or 0. Not for one that's here already.
func _next_storm() -> int:
	for i in range(1, _spells.size()):
		if _spells[i]["kind"] == STORM and _spells[i - 1]["kind"] != STORM:
			return _spells[i - 1]["until"]
	return 0


static func _tell(kind: String, line: String, world: RefCounted) -> void:
	world.happenings.tell(kind, line, [], world, {"cause": NATURE})


## The god changes it (#328): in `minutes` from now on it's `kind`, for so many hours. Then nature
## goes on with whatever would have been by then.
func change(kind: String, minutes: int, hours: int, world: RefCounted) -> void:
	if _spells.is_empty():
		_begin(world)
	var from: int = world.tick + minutes
	var until := from + hours * MINUTES_PER_HOUR
	for spell in _spells:  # more of the same comes on top
		if spell["until"] > from:
			if spell["kind"] == kind:
				until = spell["until"] + hours * MINUTES_PER_HOUR
			break
	var before: Array[Dictionary] = []
	var after: Array[Dictionary] = []
	var start: int = world.tick
	for spell in _spells:
		if start < from:
			before.append(spell.merged({"until": mini(spell["until"], from)}, true))
		if spell["until"] > until:
			after.append(spell)
		start = spell["until"]
	_spells.assign(before + [{"kind": kind, "until": until, "cause": GOD}] + after)
	_look_ahead(world)


## Turns a storm that's here, or comes within a day, into clouds. Returns false without one.
func calm(minutes: int, world: RefCounted) -> bool:
	var soon: int = world.tick + MINUTES_PER_DAY
	var from: int = world.tick
	for i in _spells.size():
		if _spells[i]["kind"] == STORM and from <= soon:
			var clouds := {"kind": CLOUDY, "until": _spells[i]["until"], "cause": GOD}
			var starts := maxi(from, world.tick + minutes)
			if i == 0 and _spells[0]["until"] > starts:
				_spells[0]["until"] = starts
				_spells.insert(1, clouds)
			elif i > 0:
				_spells[i] = clouds
			return true
		from = _spells[i]["until"]
	return false


## Whether it's this kind all the time until then.
func stays(kind: String, until: int) -> bool:
	for spell in _spells:
		if spell["kind"] != kind:
			return false
		if spell["until"] >= until:
			return true
	return false


## How long ago it rained, stormed or snowed at last.
func dry_minutes(world: RefCounted) -> int:
	return world.tick - _last_wet


func kind() -> String:
	if not is_on or _spells.is_empty():
		return CLEAR
	return DROUGHT if _is_drought else _spells[0]["kind"]


func is_wet() -> bool:
	return is_on and kind() in WET


func is_raining() -> bool:
	return is_on and kind() in [RAIN, STORM]


func rained_yesterday() -> bool:
	return _yesterday.get(RAIN, 0) + _yesterday.get(STORM, 0) > 0


func is_storming() -> bool:
	return is_on and kind() == STORM


func is_storm_coming(world: RefCounted) -> bool:
	return is_on and _next_storm() > world.tick


## In whole degrees.
func temperature(world: RefCounted) -> int:
	var minute: int = world.calendar.minute_of_day(world.tick)
	var hour := minute / float(MINUTES_PER_HOUR)
	var today: int = world.calendar.days_elapsed(world.tick)
	var luck := Ageing.roll("weather", "degrees %d" % today, world) * 2.0 - 1.0
	var degrees: float = (
		_season_degrees(today + minute / float(MINUTES_PER_DAY))
		+ cos((hour - WARMEST) / 24.0 * TAU) * _rules["day_swing"]
		+ luck * _rules["luck_degrees"]
	)
	var now: String = CLEAR if _spells.is_empty() else _spells[0]["kind"]
	return roundi(degrees + _rules["kind_degrees"].get(now, 0.0))


## Goes slowly from the middle of one season to the middle of the next.
func _season_degrees(day: float) -> float:
	var degrees: Array = _rules["season_degrees"]
	var at := fposmod(day / DAYS_PER_YEAR * degrees.size() - 0.5, degrees.size())
	var from := int(at)
	return lerpf(degrees[from], degrees[(from + 1) % degrees.size()], at - from)


func had_storm_yesterday() -> bool:
	return is_on and _yesterday.get(STORM, 0) > 0


## What the day that just ended did for a field in summer, as a share of the harvest.
func field_effect(drought_left := 1.0) -> float:
	if not is_on:
		return 0.0
	var effect := 0.0
	if _yesterday.get(RAIN, 0) >= RAINY_DAY:
		effect += _rules["field_rain"]
	if _yesterday.get(STORM, 0) > 0:
		effect += _rules["field_storm"]
	if _was_drought_yesterday:
		effect += _rules["field_drought"] * drought_left
	return effect


## The most the weather can add to a harvest or take from it, as a share.
func field_most() -> float:
	return _rules["field_most"]


## How likely people are to go to the well tonight, as a share of the usual.
func evening_factor() -> float:
	return _rules["evening_factor"].get(CLEAR if kind() == DROUGHT else kind(), 1.0)


## As in a snapshot.
func describe(world: RefCounted) -> Dictionary:
	var described := {"kind": kind(), "temperature": temperature(world)}
	if is_storm_coming(world):
		described["coming"] = STORM
	return described


## For a thought, like "rain, 9 degrees, and a storm is coming".
func text(world: RefCounted) -> String:
	var words := "%s, %d degrees" % [WORDS[kind()], temperature(world)]
	return "%s, and a storm is coming" % words if is_storm_coming(world) else words


func save_state() -> Dictionary:
	return {
		"spells": _spells.duplicate(true),
		"made": _made,
		"last_wet": _last_wet,
		"is_dry": _is_dry,
		"is_drought": _is_drought,
		"storm_told": _storm_told,
		"today": _today.duplicate(),
		"yesterday": _yesterday.duplicate(),
		"was_drought_yesterday": _was_drought_yesterday,
	}


## {} for a world from before there was any: it starts with calm days, like a new one.
func load_state(saved: Dictionary) -> void:
	_spells.clear()
	for spell: Dictionary in saved.get("spells", []):
		_spells.append(spell.merged({"until": int(spell["until"])}, true))
	_made = int(saved.get("made", 0))
	_last_wet = int(saved.get("last_wet", 0))
	_is_dry = saved.get("is_dry", false)
	_is_drought = saved.get("is_drought", false)
	_storm_told = int(saved.get("storm_told", 0))
	_today = _whole(saved.get("today", {}))
	_yesterday = _whole(saved.get("yesterday", {}))
	_was_drought_yesterday = saved.get("was_drought_yesterday", false)


static func _whole(minutes: Dictionary) -> Dictionary:
	var whole := {}
	for kind_id: String in minutes:
		whole[kind_id] = int(minutes[kind_id])
	return whole
