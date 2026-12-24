extends RefCounted
## What nobody walks through: the well, a fire, trunks, and what stands on the square (#726). The
## sim's people know its places, but the app gives them steps of their own, and a way from one
## snapshot to the next is a straight line. So the last word on every step is here: whoever would
## come too close goes around the edge.

## Somebody's middle stays this far from an edge, in metres.
const ROOM := 0.15
const CELL := 2.0
## Whoever is held up longer than this, in seconds, gets through. Between two things that stand
## close to each other there may be no way around.
const GIVES_UP := 4.0
## A longer step than this isn't walking. It only never ends inside something.
const LEAP := 0.8

var _round := {}  # cell -> [[middle, how close], ...]
var _all := []


## [middle, radius] for each.
func set_all(things: Array) -> void:
	if things == _all:
		return
	_all = things
	_round.clear()
	for thing: Array in things:
		var close: float = thing[1] + ROOM
		var from := Vector2i(((thing[0] - Vector2.ONE * close) / CELL).floor())
		var to := Vector2i(((thing[0] + Vector2.ONE * close) / CELL).floor())
		for x in range(from.x, to.x + 1):
			for z in range(from.y, to.y + 1):
				_round.get_or_add(Vector2i(x, z), []).append([thing[0], close])


## Whether nobody can stand there.
func holds(at: Vector2) -> bool:
	return _round.get(Vector2i((at / CELL).floor()), []).any(
		func(thing: Array) -> bool: return at.distance_to(thing[0]) < thing[1]
	)


## Where a step from one spot to another really ends. `goal` is the next spot on their way: whoever
## sits down on a bench or works right at something may be there.
func step(from: Vector2, to: Vector2, goal: Vector2) -> Vector2:
	var length := from.distance_to(to)
	if length < 0.0001:
		return to
	for thing: Array in _round.get(Vector2i((to / CELL).floor()), []):
		var middle: Vector2 = thing[0]
		var close: float = thing[1]
		if to.distance_to(middle) >= close or goal.distance_to(middle) < close:
			continue
		var out := from - middle
		if length > LEAP or out.length() < 0.001:
			var away := middle.direction_to(to) if to != middle else Vector2.RIGHT
			return middle + away * close
		# Along the edge, on the shorter side, by as much as the step was long.
		var turn := out.angle_to(goal - middle)
		var way := signf(turn) if absf(turn) > 0.001 else 1.0
		return middle + out.normalized().rotated(way * length / close) * close
	return to
