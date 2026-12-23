extends RefCounted
## Where the app opens (#555): low and close to the well, so that it feels like arriving in the
## village, and on the side from where one sees the most of it. Never in a house, a tree or a hill.

## How far from the middle and how high above the ground, in metres, and how far down it looks.
## Tuned by the picture: from 14 m back and 9 m up faces were too small.
const BACK := 11.5
const UP := 6.4
const DOWN := deg_to_rad(21.0)

## A ship is bigger than a well. And how far from straight inland, in radians, the best first.
const WRECK_BACK := 15.0
const WRECK_SIDES: Array[float] = [0.5, -0.5, 0.25, -0.25, 0.0, 0.8, -0.8, 1.1, -1.1]

const WAYS := 24
## If no side is free it's tried again so much higher.
const HIGHER := 3.0
const TRIES := 6
## Room to a wall, and to the middle of a tree, in metres.
const ROOM := 1.2
const TREE_ROOM := 3.4
## So high up the camera is over the trees.
const TREE_TOPS := 10.0
## Houses count that are this far from the camera and inside this angle from the middle of the
## picture, the nearer the more.
const SEES := 48.0
const HALF_WIDE := deg_to_rad(44.0)
## And those farther away only when there's nothing else, like a wreck on the beach.
const FAR_AWAY := 0.01
const TOO_NEAR := 9.0
## A roof right in front of the camera hides more than it shows.
const IN_THE_WAY := 0.8
## What's looked at: about as high as people.
const EYES := 1.2


## `buildings` is the room of everything high, `trees` where they stand, and `height_at` gives
## the ground. The last one must be the same for the same village, or it opens elsewhere each time.
static func view(
	middle: Vector2, buildings: Array[AABB], trees: Array, height_at: Callable
) -> Transform3D:
	for i in TRIES:
		var best := Transform3D()
		var most := -INF
		var in_the_way := trees if UP + HIGHER * i < TREE_TOPS else []
		for way in WAYS:
			var from := _from(middle, TAU * way / WAYS, UP + HIGHER * i, height_at)
			if (
				is_free(from.origin, buildings, in_the_way)
				and _sees(from, middle, buildings, height_at)
			):
				var worth := _worth(from, buildings)
				if worth > most:
					best = from
					most = worth
		if most > -INF:
			return best
	return _from(middle, 0.0, UP + HIGHER * TRIES, height_at)


## The wreck on the beach with the sea behind it, a little from the side: that's what one sees until
## the first house stands. `at` is where it lies, on an island around (0, 0).
static func wreck_view(
	at: Vector2, buildings: Array[AABB], trees: Array, height_at: Callable
) -> Transform3D:
	var inland := (-at).angle()
	for i in TRIES:
		for aside in WRECK_SIDES:
			var from := _from(at, inland + aside, UP + HIGHER * i, height_at, WRECK_BACK)
			if is_free(from.origin, buildings, trees) and _sees(from, at, buildings, height_at):
				return from
	return _from(at, inland, UP + HIGHER * TRIES, height_at, WRECK_BACK)


## Whether a camera has room there.
static func is_free(at: Vector3, buildings: Array[AABB], trees: Array) -> bool:
	for box in buildings:
		if box.grow(ROOM).has_point(at):
			return false
	return trees.all(
		func(tree: Vector2) -> bool: return tree.distance_to(Vector2(at.x, at.z)) > TREE_ROOM
	)


static func _from(
	middle: Vector2, way: float, up: float, height_at: Callable, back := BACK
) -> Transform3D:
	var out := Vector2.from_angle(way)
	var at := middle + out * back
	var ground: float = maxf(height_at.call(at.x, at.y), height_at.call(middle.x, middle.y))
	var turned := Basis.from_euler(Vector3(-DOWN, atan2(out.x, out.y), 0.0))
	return Transform3D(turned, Vector3(at.x, ground + up, at.y))


## Whether no house stands between it and the middle. What's in the middle itself doesn't count.
static func _sees(
	from: Transform3D, middle: Vector2, buildings: Array[AABB], height_at: Callable
) -> bool:
	var to := Vector3(middle.x, height_at.call(middle.x, middle.y) + EYES, middle.y)
	return buildings.all(
		func(box: AABB) -> bool:
			return box.grow(ROOM).has_point(to) or not box.intersects_segment(from.origin, to)
	)


## The more houses in the picture, and the nearer they are, the better.
static func _worth(from: Transform3D, buildings: Array[AABB]) -> float:
	var ahead := Vector2(-from.basis.z.x, -from.basis.z.z).normalized()
	var worth := 0.0
	for box in buildings:
		var center := box.get_center()
		var way := Vector2(center.x - from.origin.x, center.z - from.origin.z)
		var far := way.length()
		if absf(way.angle_to(ahead)) > HALF_WIDE:
			continue
		if far > SEES:
			worth += FAR_AWAY
			continue
		worth += 1.0 - 0.6 * far / SEES if far > TOO_NEAR else -IN_THE_WAY
	return worth
