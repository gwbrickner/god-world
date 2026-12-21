extends RefCounted
## Turns elapsed real time into a number of ticks to run. This is the only
## place speed exists: it decides how often ticks run, never what one does.

## Normal speed: 1440 ticks (one game day) take 2 real hours.
const NORMAL_SECONDS_PER_TICK := 5.0

var _seconds_per_tick: float
var _max_ticks_per_frame: int
var _elapsed := 0.0


func _init(max_ticks_per_frame: int, seconds_per_tick := NORMAL_SECONDS_PER_TICK) -> void:
	assert(max_ticks_per_frame > 0 and seconds_per_tick > 0.0)
	_max_ticks_per_frame = max_ticks_per_frame
	_seconds_per_tick = seconds_per_tick


## Adds real seconds and returns how many ticks to run this frame. After a
## stall that's capped, so the world catches up over several frames (decision
## 0012). Everything not run yet carries over, so no game time is lost.
func advance(real_seconds: float) -> int:
	_elapsed += maxf(real_seconds, 0.0)
	var due := mini(floori(_elapsed / _seconds_per_tick), _max_ticks_per_frame)
	_elapsed -= due * _seconds_per_tick
	return due
