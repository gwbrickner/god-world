extends RefCounted
## Turns elapsed real time into a number of ticks to run. This is the only
## place speed exists: it decides how often ticks run, never what one does.

## Normal speed: 1440 ticks (one game day) take 2 real hours.
const NORMAL_SECONDS_PER_TICK := 5.0

var _seconds_per_tick: float
var _elapsed := 0.0


func _init(seconds_per_tick := NORMAL_SECONDS_PER_TICK) -> void:
	assert(seconds_per_tick > 0.0)
	_seconds_per_tick = seconds_per_tick


## Adds real seconds and returns how many ticks are now due. The remainder
## carries over, so uneven frames don't make the clock drift.
func advance(real_seconds: float) -> int:
	_elapsed += maxf(real_seconds, 0.0)
	var due := floori(_elapsed / _seconds_per_tick)
	_elapsed -= due * _seconds_per_tick
	return due
