extends RefCounted
## What sheep and hens do all day (#630). The sim only says how many are in a pen, so this makes
## up where each of them stands, from the pen, their number and the clock alone: it's the same on
## every device. Everything is in the pen's own metres, and `door` is at the front.

const SHEEP := "sheep"
const CHICKEN := "chicken"
## Lead's placeholder: more than so many of a kind don't show.
const MOST := 12

## The ground inside the fence, and what stands on it: the shelter and the trough.
const INSIDE := Rect2(-2.55, -1.95, 5.1, 3.9)
const SHELTER := Rect2(-2.65, -2.3, 2.5, 2.1)
const TROUGH := Rect2(0.1, 0.8, 2.2, 1.6)
## From here a straight way leads everywhere, also under the roof.
const HUB := Vector2(-0.2, 0.3)
## Through the gate, and in front of it.
const GATE := Vector2(0.0, 3.2)
## Under the roof there's room for some of each. The others lie down where they are.
const ROOF := {
	SHEEP: [Vector2(-2.0, -0.75), Vector2(-1.35, -0.75), Vector2(-0.7, -0.75)],
	CHICKEN:
	[
		Vector2(-2.3, -0.35),
		Vector2(-1.85, -0.35),
		Vector2(-1.35, -0.35),
		Vector2(-0.9, -0.35),
		Vector2(-0.45, -0.35)
	],
}

## How far apart they stand, and how close to a fence or a wall, in metres.
const APART := {SHEEP: 0.7, CHICKEN: 0.5}
const ROOM := {SHEEP: 0.32, CHICKEN: 0.16}
const BESIDE_A_SHEEP := 0.42
## Each moves on to another spot every so many minutes of the game, and does something else more
## often than that.
const MOVES_ON := 24
const CHANGES := 7
const NIGHT_FROM := 21.0
const NIGHT_TO := 5.0
const STORMS: Array[String] = ["storm"]
## By day, and how often each: the longer the list of a word, the more of it.
const DAY := {
	SHEEP: ["eat", "eat", "eat", "stand", "stand", "shake"],
	CHICKEN: ["scratch", "scratch", "eat", "eat", "stand", "flap"],
}

static var _spots := {}


## Every spot in the pen where one of this kind can stand, always in the same order.
static func spots(kind: String) -> Array[Vector2]:
	if kind not in _spots:
		var found: Array[Vector2] = []
		var apart: float = APART[kind]
		var room: float = ROOM[kind]
		var inside := INSIDE.grow(-room)
		for i in floori(inside.size.x / apart) + 1:
			for k in floori(inside.size.y / apart) + 1:
				var at := inside.position + Vector2(i, k) * apart
				if not _is_built(at, room):
					found.append(at)
		_spots[kind] = found
	return _spots[kind]


static func _is_built(at: Vector2, room: float) -> bool:
	return SHELTER.grow(room).has_point(at) or TROUGH.grow(room).has_point(at)


## Where all of them stand at this tick, sheep first: [kind, spot] for each. With `takes_cover`
## as many as there's room for are under the roof. All of a kind move on by the same step, so no
## two of them ever have the same spot, and hens keep away from under the sheep.
static func arrange(pen: String, sheep: int, hens: int, tick: int, takes_cover: bool) -> Array:
	var found := []
	for kind: String in [SHEEP, CHICKEN]:
		var all := spots(kind)
		var turn := (tick + luck([pen, kind]) % MOVES_ON) / MOVES_ON
		var next := (luck([pen, kind, "first"]) + turn * 3) % all.size()
		var step := _stride(all.size())
		for i in mini(sheep if kind == SHEEP else hens, MOST):
			var is_covered: bool = takes_cover and i < ROOF[kind].size()
			for tries in all.size() if kind == CHICKEN else 0:
				if is_covered or _is_free(all[next], found):
					break
				next = (next + step) % all.size()
			found.append([kind, ROOF[kind][i] if is_covered else all[next]])
			next = (next + step) % all.size()
	return found


static func _is_free(at: Vector2, found: Array) -> bool:
	return found.all(
		func(one: Array) -> bool:
			return one[1].distance_to(at) > (BESIDE_A_SHEEP if one[0] == SHEEP else 0.1)
	)


## A step that comes by every spot before it comes by one again.
static func _stride(count: int) -> int:
	for step: int in [5, 7, 11, 3, 1]:
		if count % step != 0 or step == 1:
			return step
	return 1


## A word of animal_moves.json.
static func doing(pen: String, kind: String, i: int, tick: int, hour: float) -> String:
	var chance := luck([pen, kind, i, (tick + i * 3) / CHANGES])
	if hour >= NIGHT_FROM or hour < NIGHT_TO:
		return "sleep"
	var words: Array = DAY[kind]
	return words[chance % words.size()]


## The way from one spot in the pen to another, around what stands in it.
static func way(from: Vector2, to: Vector2) -> Array[Vector2]:
	var found: Array[Vector2] = []
	if not is_clear(from, to):
		found.append(HUB)
	found.append(to)
	return found


static func is_clear(from: Vector2, to: Vector2) -> bool:
	for box: Rect2 in [SHELTER.grow(-0.2), TROUGH]:
		for step in 13:
			if box.has_point(from.lerp(to, step / 12.0)):
				return false
	return true


## A number that's always the same for the same things. The hash of a text alone is nearly the same
## for "sheep 4" and "sheep 5", and they'd all do nearly the same.
static func luck(of: Array) -> int:
	return hash(of)
