extends RefCounted
## People like to walk where others have walked, so paths form by themselves (#605). A way is worked
## out as ever, and then each long straight stretch of it bends a little toward the most trodden
## ground beside it. Everything about a walk is settled when they set off, so both levels of detail
## agree. The numbers are placeholders, from ten days on the beach.

const Ground := preload("res://ground.gd")

## How much cheaper the most trodden ground is.
const PULL := 0.5
## Ground that's trodden this much pulls half as strongly as it can. What's trodden more always
## pulls more, so a wide strip gets narrower.
const HALF_PULL := 40.0
## Wading costs this many times as much, so nobody bends into the water.
const WADING := 3.0

## Shorter stretches stay straight. In meters.
const SHORTEST := 8.0
const STEP := 3.0
## So many lanes on each side of the straight way, and how far apart they are. From one step to the
## next they change by one lane at most, so a way never gets more than 12% longer.
const LANES := 3
const LANE := 1.5

## For measuring only: 0 is as if this weren't there.
static var pull := PULL


## The way from a point through a path's points, bent toward what's trodden.
static func bend(from: Vector2, path: PackedVector2Array, world: RefCounted) -> PackedVector2Array:
	if not world.ground.is_made() or pull <= 0.0:
		return path
	var found := PackedVector2Array()
	var at := from
	for point in path:
		if at.distance_to(point) >= SHORTEST:
			found.append_array(_stretch(at, point, world))
		found.append(point)
		at = point
	return found


## The points between two ends of a straight stretch, or none if it stays straight.
static func _stretch(from: Vector2, to: Vector2, world: RefCounted) -> PackedVector2Array:
	var steps := roundi(from.distance_to(to) / STEP)
	var aside := (to - from).normalized().orthogonal() * LANE
	var width := 2 * LANES + 1
	# The cheapest way to each lane at each step, step by step. The ends are on the middle lane.
	var spent := PackedFloat32Array()
	spent.resize(width)
	spent.fill(INF)
	spent[LANES] = 0.0
	var costs := _costs(from, to, 0, steps, aside, world)
	var came_from: Array[PackedInt32Array] = []
	for step in range(1, steps + 1):
		var here := _costs(from, to, step, steps, aside, world)
		var now := PackedFloat32Array()
		now.resize(width)
		now.fill(INF)
		var best := PackedInt32Array()
		best.resize(width)
		var along := from.distance_to(to) / steps
		var most := mini(mini(step, steps - step), LANES)
		for lane in range(LANES - most, LANES + most + 1):
			for before in range(maxi(lane - 1, 0), mini(lane + 2, width)):
				if spent[before] == INF:
					continue
				var far := along if before == lane else Vector2(along, LANE).length()
				var cost := spent[before] + far * (costs[before] + here[lane]) / 2.0
				# When it's all the same, nearer to the straight way.
				if cost < now[lane] - 0.0001:
					now[lane] = cost
					best[lane] = before
		came_from.append(best)
		spent = now
		costs = here
	var lanes := PackedInt32Array()
	lanes.resize(steps + 1)
	lanes[steps] = LANES
	for step in range(steps, 0, -1):
		lanes[step - 1] = came_from[step - 1][lanes[step]]
	return _points(from, to, lanes, aside, world)


## What a metre costs in each lane at one step.
static func _costs(
	from: Vector2, to: Vector2, step: int, steps: int, aside: Vector2, world: RefCounted
) -> PackedFloat32Array:
	var found := PackedFloat32Array()
	var middle := from.lerp(to, float(step) / steps)
	for lane in 2 * LANES + 1:
		var cell := Ground.cell_of(middle + aside * (lane - LANES))
		if cell < 0 or world.ground.is_water[cell]:
			found.append(WADING)
			continue
		var trodden := float(world.ground.trodden[cell])
		found.append(1.0 - pull * trodden / (trodden + HALF_PULL))
	return found


## Softly round, and only if nothing stands in it.
static func _points(
	from: Vector2, to: Vector2, lanes: PackedInt32Array, aside: Vector2, world: RefCounted
) -> PackedVector2Array:
	var steps := lanes.size() - 1
	var found := PackedVector2Array()
	var is_straight := true
	for step in range(1, steps):
		var off := (lanes[step - 1] + 2.0 * lanes[step] + lanes[step + 1]) / 4.0 - LANES
		is_straight = is_straight and is_zero_approx(off)
		found.append(from.lerp(to, float(step) / steps) + aside * off)
	if is_straight:
		return PackedVector2Array()
	var at := from
	for point in found + PackedVector2Array([to]):
		if not world.is_clear(at, point):
			return PackedVector2Array()
		at = point
	return found
