extends RefCounted
## How fast the world runs (decision 0016): idle with nobody watching, normal
## with a client connected, and fast-forward when a client asks for it. Only
## decides how often ticks run (core rule 4). Not saved: a server starts idle, unless its world
## never is (`never_idle`, decision 0054).

## The first client connected, or the last one left.
signal watched_changed(is_watched: bool)

const Calendar := preload("res://calendar.gd")

const IDLE := "idle"
const NORMAL := "normal"
const FAST := "fast"

## The tick a fast-forward ends at.
const NO_TARGET := -1

var mode := IDLE
var until_tick := NO_TARGET

var _seconds_per_tick: Dictionary
var _is_watched := false
var _unwatched := IDLE  # the mode with nobody connected


## Takes `seconds_per_tick` from content/config/world.json.
func _init(seconds_per_tick: Dictionary) -> void:
	_seconds_per_tick = seconds_per_tick


## For a check on a throwaway world: how long a tick takes at fast instead (#295).
func set_fast(seconds: float) -> void:
	_seconds_per_tick = _seconds_per_tick.merged({FAST: seconds}, true)


## For the live world: normal speed, watched or not.
func never_idle() -> void:
	_unwatched = NORMAL
	if not _is_watched:
		_change(NORMAL)


func seconds_per_tick() -> float:
	return _seconds_per_tick[mode]


## Call when the number of connected clients may have changed. The first one
## wakes the world up. When the last one leaves it goes idle, or back to normal
## if it never idles. Either way that ends any fast-forward.
func set_client_count(count: int) -> void:
	if (count > 0) == _is_watched:
		return
	_is_watched = count > 0
	_change(NORMAL if _is_watched else _unwatched)
	watched_changed.emit(_is_watched)


func go_normal() -> void:
	_change(NORMAL)


## Fast-forwards until a tick, or until told otherwise without one.
func go_fast(until := NO_TARGET) -> void:
	_change(FAST, until)


## Call after every tick, so a fast-forward ends exactly on its target.
func on_tick(tick: int) -> void:
	if until_tick != NO_TARGET and tick >= until_tick:
		_change(NORMAL)


## The tick that an `until` from a set_speed message means.
static func target_tick(until: Dictionary, tick: int, calendar: Calendar) -> int:
	if "days" in until:
		return tick + int(until["days"]) * Calendar.MINUTES_PER_DAY
	if until["next"] == "morning":
		return calendar.next_morning(tick)
	return calendar.next_season(tick)


## As the sim-client contract's `speed`.
func to_message(calendar: Calendar) -> Dictionary:
	if until_tick == NO_TARGET:
		return {"mode": mode, "until_tick": null, "until_text": null}
	return {"mode": mode, "until_tick": until_tick, "until_text": calendar.time_text(until_tick)}


func _change(new_mode: String, until := NO_TARGET) -> void:
	mode = new_mode
	until_tick = until
