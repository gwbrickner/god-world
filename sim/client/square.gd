extends RefCounted
## What stands around the well, where everybody comes by (#556): a bench among flowers, barrels
## and crates, a basket somebody has put down, a washing line. It's laid out by rule, the same on
## every device, and only in the gaps between the ways that people take to the well.

const ModelSet := preload("res://client/look/model_set.gd")
const Yard := preload("res://client/yard.gd")

## How much room things need around their middle, in metres. People can brush past the rest.
const ROOM := {
	"bench": 0.8, "barrel": 0.4, "crate": 0.45, "crate_02": 0.6, "clothesline": 1.8, "food": 0.3
}
const SOFT_ROOM := 0.2

## Each group: its things as [model, part, x, z, turn in degrees, size]. The first one is what
## it's about, and without it there's no group. Its front looks at the well.
const GROUPS := [
	[
		["bench", "", 0.0, 0.0, 0.0, 1.0],
		["daisies", "", -1.15, 0.1, 0.0, 1.0],
		["clover", "", 1.2, -0.1, 40.0, 0.9],
		["cornflowers", "", 0.3, -0.75, 110.0, 1.0],
	],
	[
		["barrel", "", -0.5, 0.0, 0.0, 1.0],
		["barrel", "", 0.32, -0.25, 70.0, 0.92],
		["crate", "", 0.45, 0.62, 24.0, 1.0],
		["buttercups", "", -0.9, -0.75, 0.0, 0.9],
	],
	[
		["crate_02", "", 0.0, 0.0, -20.0, 1.0],
		["crate", "", -0.95, 0.25, 35.0, 0.9],
		["food", "basket", 0.85, 0.55, 0.0, 1.2],
		["yarrow", "", 0.6, -0.8, 0.0, 1.0],
	],
	[["clothesline", "", 0.0, 0.0, 0.0, 1.0], ["daisies", "", 1.7, -0.5, 0.0, 1.0]],
	[
		["bench", "", 0.0, 0.0, 0.0, 1.0],
		["barrel", "", 1.25, -0.05, 0.0, 0.85],
		["cornflowers", "", -1.1, -0.2, 0.0, 1.0],
	],
	[
		["yarrow", "", 0.0, 0.0, 0.0, 1.2],
		["daisies", "", 0.8, 0.35, 60.0, 1.1],
		["buttercups", "", -0.7, 0.4, 10.0, 1.1],
	],
]
## With so many houses each of them comes. People who have just been shipwrecked have next to
## nothing.
const HOMES_FOR: Array[int] = [1, 1, 0, 2, 3, 1]
## How far from the well they can be, in metres. The well needs room itself.
const NEAREST := 4.6
const FARTHEST := 11.0
const TRIES := 240
## Fewer than this in one place look lost.
const TOGETHER := 2
## In a big village some find no gap. Then small ones come again, until there are so many things.
const AGAIN: Array[int] = [1, 5, 2, 5, 1]
const ENOUGH := 14
const BIG_FROM := 4
## Half as wide as people need on their way.
const WAY := 0.6
## Things of two groups keep this far from each other, so that one can walk around them.
const APART := 1.2


## Where the groups go, seen from the well: [number of the group, place, turn in radians, the
## numbers of the things that have room]. `ways` is where people go from there, and `is_free`
## says whether a Rect2, also seen from the well, has nothing built in it. With many houses the
## gaps are narrow, so each thing is looked at by itself.
static func lay_out(world: String, ways: Array[Vector2], is_free: Callable, homes := 9) -> Array:
	var found := []
	var taken := []  # [place, room] of every thing
	var numbers: Array = range(GROUPS.size()) + AGAIN
	for turn_number in numbers.size():
		var number: int = numbers[turn_number]
		var is_full := taken.size() >= ENOUGH or homes < BIG_FROM
		if turn_number >= GROUPS.size() and is_full:
			break
		if homes < HOMES_FOR[number]:
			continue
		var random := RandomNumberGenerator.new()
		random.seed = ("square %s %d" % [world, turn_number]).hash()
		var best := []
		for i in TRIES:
			# Closer first, because there one sees it best.
			var out := lerpf(NEAREST, FARTHEST, float(i) / TRIES)
			var at := Vector2.from_angle(random.randf() * TAU) * out
			var turn := atan2(-at.x, -at.y) + random.randf_range(-0.25, 0.25)
			var kept := _what_fits(number, at, turn, ways, taken, is_free)
			if kept.size() > (best[3].size() if not best.is_empty() else TOGETHER - 1):
				best = [number, at, turn, kept]
			if kept.size() == GROUPS[number].size():
				break
		if not best.is_empty():
			found.append(best)
			for thing: int in best[3]:
				taken.append([spot_of(best, thing), room_of(number, thing)])
	return found


## Where a thing of a group is, seen from the well.
static func spot_of(group: Array, thing: int) -> Vector2:
	var about: Array = GROUPS[group[0]][thing]
	return group[1] + Vector2(about[2], about[3]).rotated(-group[2])


static func room_of(number: int, thing: int) -> float:
	return ROOM.get(GROUPS[number][thing][0], SOFT_ROOM)


static func _what_fits(
	number: int, at: Vector2, turn: float, ways: Array[Vector2], taken: Array, is_free: Callable
) -> Array[int]:
	var kept: Array[int] = []
	for thing in GROUPS[number].size():
		var spot := spot_of([number, at, turn], thing)
		var room := room_of(number, thing)
		var is_apart := taken.all(
			func(other: Array) -> bool: return spot.distance_to(other[0]) > room + other[1] + APART
		)
		if (
			is_apart
			and spot.length() - room > NEAREST - 1.5
			and _is_beside(spot, room, ways)
			and is_free.call(Rect2(spot, Vector2.ZERO).grow(room))
		):
			kept.append(thing)
		elif thing == 0:
			break
	return kept


## Whether nobody on one of these ways comes too near.
static func _is_beside(at: Vector2, room: float, ways: Array[Vector2]) -> bool:
	return ways.all(
		func(to: Vector2) -> bool:
			var nearest := Geometry2D.get_closest_point_to_segment(at, Vector2.ZERO, to)
			return nearest.distance_to(at) > room + WAY
	)


## Puts all of it there, under one node that stands where the well is.
static func build(layout: Array, models: ModelSet) -> Node3D:
	var square := Node3D.new()
	square.name = "Square"
	for one: Array in layout:
		var group := Node3D.new()
		square.add_child(group)
		group.position = Vector3(one[1].x, 0.0, one[1].y)
		group.rotation.y = one[2]
		for i: int in one[3]:
			var thing: Array = GROUPS[one[0]][i]
			var at := Vector3(thing[2], 0.0, thing[3])
			var placed := models.place(group, thing[0], at, thing[4], thing[5])
			if thing[0] == Yard.WASHING:
				placed.name = Yard.WASHING
			Yard.show_only(placed, thing[1])
	return square
