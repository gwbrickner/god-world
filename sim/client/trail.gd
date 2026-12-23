extends RefCounted
## The way somebody still has to go to where the sim has them. The sim's people cross the island
## faster than legs can carry them. So the app may let them fall behind a little, and catch up
## while they stand somewhere.

## In game minutes. Whoever would fall behind farther goes as fast as it takes.
const MOST_BEHIND := 6
## In metres. Closer than this they're there, or rounding could keep them on the way for good.
const CLOSE := 0.001

## Where they are, on the island. The crowd moves it too, for steps that aren't the sim's.
var at := Vector2.INF
## Where the sim had them last.
var last := Vector2.INF

## Where the sim had them after each snapshot since then, when, and what they carried on the
## way there.
var _points: Array[Vector2] = []
var _ticks: Array[int] = []
var _loads: Array[String] = []


## They're somewhere at once: a new one, or after a gap in the messages.
func put(spot: Vector2) -> void:
	at = spot
	last = spot
	_points.clear()
	_ticks.clear()
	_loads.clear()


func add(spot: Vector2, tick: int, carrying: String) -> void:
	if spot == last:
		return
	last = spot
	_points.append(spot)
	_ticks.append(tick)
	_loads.append(carrying)


## They leave the sim's way here, for steps of their own.
func leave() -> void:
	_points.clear()
	_ticks.clear()
	_loads.clear()


func is_there() -> bool:
	return _points.is_empty()


## What they carry on this part of the way.
func carrying() -> String:
	return "" if is_there() else _loads[0]


## The next spot on the way.
func next() -> Vector2:
	return last if is_there() else _points[0]


func length() -> float:
	return _length_of(_points.size())


## Goes on for `delta` seconds, no faster than `top` metres a second unless they're too late.
## `seconds_left` is when the sim is there, `now` its tick, and `per_tick` how long one takes.
func go(delta: float, top: float, seconds_left: float, now: int, per_tick: float) -> void:
	if is_there():
		return
	var speed := minf(length() / maxf(seconds_left, delta), top)
	var late := _ticks.filter(func(tick: int) -> bool: return tick <= now - MOST_BEHIND).size()
	if late > 0:
		speed = maxf(speed, _length_of(late) / maxf(per_tick, delta))
	var left := speed * delta
	while not is_there() and left > 0.0:
		var step := at.distance_to(_points[0])
		if step > left + CLOSE:
			at = at.move_toward(_points[0], left)
			return
		left -= step
		at = _points.pop_front()
		_ticks.pop_front()
		_loads.pop_front()


func _length_of(count: int) -> float:
	var total := 0.0
	var from := at
	for i in count:
		total += from.distance_to(_points[i])
		from = _points[i]
	return total
