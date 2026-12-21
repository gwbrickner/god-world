extends RefCounted
## The simulated world. `step()` is the only thing that moves time forward,
## and it never reads real time (core rule 4).

const Calendar := preload("res://calendar.gd")

## Game minutes since the world began. Read-only outside this class.
var tick: int:
	get:
		return _tick

var calendar: Calendar

var _tick := 0


func _init(config: Dictionary) -> void:
	calendar = Calendar.new(config)


## Runs exactly one tick (one game minute).
func step() -> void:
	_tick += 1


func time_text() -> String:
	return calendar.time_text(_tick)
