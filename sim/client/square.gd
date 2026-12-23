extends RefCounted
## What stands around the well, where everybody comes by (#556): a bench among flowers, barrels
## and crates, a basket somebody has put down, a washing line. It's laid out by rule, the same on
## every device, and only in the gaps between the ways that people take to the well.

const ModelSet := preload("res://client/look/model_set.gd")
const Yard := preload("res://client/yard.gd")

## Each group: how much room it needs around its middle, in metres, and its things as [model,
## part, x, z, turn in degrees, size]. Its front looks at the well.
const GROUPS := [
	[
		1.5,
		[
			["bench", "", 0.0, 0.0, 0.0, 1.0],
			["daisies", "", -1.15, 0.1, 0.0, 1.0],
			["poppies", "", 1.2, -0.1, 40.0, 0.9],
			["cornflowers", "", 0.3, -0.75, 110.0, 1.0],
		]
	],
	[
		1.3,
		[
			["barrel", "", -0.5, 0.0, 0.0, 1.0],
			["barrel", "", 0.32, -0.25, 70.0, 0.92],
			["crate", "", 0.45, 0.62, 24.0, 1.0],
			["buttercups", "", -0.9, -0.75, 0.0, 0.9],
		]
	],
	[
		1.3,
		[
			["crate_02", "", 0.0, 0.0, -20.0, 1.0],
			["crate", "", -0.95, 0.25, 35.0, 0.9],
			["food", "basket", 0.85, 0.55, 0.0, 1.2],
			["yarrow", "", 0.6, -0.8, 0.0, 1.0],
		]
	],
	[2.2, [["washing", "", 0.0, 0.0, 0.0, 1.0], ["daisies", "", 1.7, -0.5, 0.0, 1.0]]],
	[
		1.4,
		[
			["bench", "", 0.0, 0.0, 0.0, 1.0],
			["barrel", "", 1.25, -0.05, 0.0, 0.85],
			["cornflowers", "", -1.1, -0.2, 0.0, 1.0],
		]
	],
	[
		1.2,
		[
			["poppies", "", 0.0, 0.0, 0.0, 1.2],
			["daisies", "", 0.8, 0.35, 60.0, 1.1],
			["buttercups", "", -0.7, 0.4, 10.0, 1.1],
		]
	],
]
## How far from the well they can be, in metres, the nearest first. The well needs room itself.
const RINGS := [5.2, 6.6, 8.2]
const TRIES := 40
## Half as wide as people need on their way.
const WAY := 0.9
## Groups keep this far from each other, so that one can walk around each.
const APART := 1.4


## Where the groups go, seen from the well: [number of the group, place, turn in radians].
## `ways` is where people go from there, and `is_free` says whether a Rect2 around a spot, also
## seen from the well, has nothing built in it. What finds no gap is left out.
static func lay_out(world: String, ways: Array[Vector2], is_free: Callable) -> Array:
	var random := RandomNumberGenerator.new()
	random.seed = ("square" + world).hash()
	var found := []
	for number in GROUPS.size():
		var room: float = GROUPS[number][0]
		for i in TRIES:
			var ring: float = RINGS[i * RINGS.size() / TRIES]
			var at := Vector2.from_angle(random.randf() * TAU) * (ring + room * 0.5)
			var is_apart := found.all(
				func(other: Array) -> bool:
					var needs: float = GROUPS[other[0]][0] + room + APART
					return at.distance_to(other[1]) > needs
			)
			if not is_apart or not _is_beside(at, room, ways):
				continue
			if is_free.call(Rect2(at, Vector2.ZERO).grow(room)):
				# Its front, +z, looks back at the well, give or take.
				found.append([number, at, atan2(-at.x, -at.y) + random.randf_range(-0.25, 0.25)])
				break
	return found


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
		for thing: Array in GROUPS[one[0]][1]:
			var at := Vector3(thing[2], 0.0, thing[3])
			Yard.show_only(models.place(group, thing[0], at, thing[4], thing[5]), thing[1])
	return square
