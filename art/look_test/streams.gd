class_name Streams
extends RefCounted
## Where the streams run. The sim only says which cells of its grid are a stream. This makes smooth
## lines of them, each from its spring down to the sea or into another stream, and digs their beds
## into the ground. StreamWater draws what's in them.
##
##   var streams := Streams.new(cells, 2.0, height_at, island_radius)
##   heights = streams.dig(heights, points_to_a_side, metres_between_them)
##
## `cells` are the middles of the cells, and `height_at` says how high the ground is before
## anything is dug: height_at.call(x, z).

## Half of how wide the water is at the spring's end and at the sea.
const NARROW := 0.55
const WIDE := 0.95
## The spring is a small round pool.
const POOL := 0.85
const POOL_ENDS := 2.4
## How far down the water lies from the bank, and the bottom.
const BANK := 0.11
const DEEP := 0.34
## The ground beside the water is as high as the bank this far, and lies as it did from here on.
const LEVEL_TO := 0.7
const BLENDS_TO := 2.0
const STEP := 0.5
## A side arm of fewer cells is only a corner that the way cut.
const LEAST_CELLS := 2
## How far it runs on into the sea, and how low the shore gets there.
const INTO_SEA: Array[float] = [1.2, 2.6, 4.2, 6.0]
const WANDERS := 0.75
## Over so many points it comes to the height of the stream that it runs into.
const MEETS_OVER := 8


## One stream. `points` lie on the water, `half` is half of how wide it is there.
class Line:
	extends RefCounted
	var points := PackedVector3Array()
	var half := PackedFloat32Array()
	var ends_in_sea := false
	## The stream that it runs into, if there is one.
	var into: Line

	## How far that is from the water's edge, below 0 in the water.
	func off(at: Vector2) -> float:
		var closest := INF
		for i in points.size():
			closest = minf(closest, at.distance_to(Vector2(points[i].x, points[i].z)) - half[i])
		return closest

	func length() -> float:
		return (points.size() - 1) * STEP

	## Which way it runs there, flat.
	func way(i: int) -> Vector2:
		var along := points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]
		return Vector2(along.x, along.z).normalized()

	## How steep it falls there, in metres for each metre.
	func falls(i: int) -> float:
		var ahead := mini(i + 1, points.size() - 1)
		var behind := maxi(i - 1, 0)
		return (points[behind].y - points[ahead].y) / maxf((ahead - behind) * STEP, STEP)


var lines: Array[Line] = []

var _cell := 2.0
var _height_at: Callable
var _radius := 0.0
## Square of one metre -> how far its middle is from the water's edge.
var _near := {}


func _init(cells: Array[Vector2], cell: float, height_at: Callable, radius: float) -> void:
	_cell = cell
	_height_at = height_at
	_radius = radius
	var ways := _trace(cells)
	for way: Array in ways:
		var into: Line = null
		if way[2]:
			var mouth: Vector2 = way[0][-1]
			for line in lines:
				if into == null or line.off(mouth) < into.off(mouth):
					into = line
		lines.append(_line(way[0], way[1], into))
	for line in lines:
		for i in line.points.size():
			_remember(line.points[i], line.half[i])


## How far it is from there to the water's edge, below 0 in the water. INF for more than about
## three metres. Nothing grows and nobody sits closer than 0.5.
func off(at: Vector2) -> float:
	return _near.get(Vector2i(at.floor()), INF)


## The same heights with the beds in them. They're row by row, `size` to a side and `apart` metres
## from each other, with the middle at 0, 0.
func dig(heights: PackedFloat32Array, size: int, apart: float) -> PackedFloat32Array:
	var dug := heights.duplicate()
	var middle := (size - 1) / 2.0
	var closest := {}  # point -> [how far off the middle, bank, half]
	for line in lines:
		for i in line.points.size() - 1:
			_look_around(line, i, size, apart, middle, closest)
	for point: int in closest:
		var near: Array = closest[point]
		var beyond: float = near[0] - near[2]
		var natural := heights[point]
		var share := smoothstep(LEVEL_TO, BLENDS_TO, beyond)
		var bed: float = DEEP * (1.0 - smoothstep(-0.35 * near[2], LEVEL_TO, beyond))
		dug[point] = lerpf(near[1], natural, share) - bed
	return dug


func _look_around(
	line: Line, i: int, size: int, apart: float, middle: float, closest: Dictionary
) -> void:
	var from := Vector2(line.points[i].x, line.points[i].z)
	var to := Vector2(line.points[i + 1].x, line.points[i + 1].z)
	var reach := line.half[i] + BLENDS_TO + STEP
	var low := ((from - Vector2.ONE * reach) / apart + Vector2.ONE * middle).ceil()
	var high := ((from + Vector2.ONE * reach) / apart + Vector2.ONE * middle).floor()
	for row in range(maxi(int(low.y), 0), mini(int(high.y), size - 1) + 1):
		for column in range(maxi(int(low.x), 0), mini(int(high.x), size - 1) + 1):
			var at := (Vector2(column, row) - Vector2.ONE * middle) * apart
			var on_line := Geometry2D.get_closest_point_to_segment(at, from, to)
			var away := at.distance_to(on_line)
			if away > line.half[i] + BLENDS_TO:
				continue
			var point := row * size + column
			if point in closest and closest[point][0] - closest[point][2] <= away - line.half[i]:
				continue
			var share := from.distance_to(on_line) / STEP
			var bank := lerpf(line.points[i].y, line.points[i + 1].y, share) + BANK
			closest[point] = [away, bank, line.half[i]]


func _remember(at: Vector3, half: float) -> void:
	var here := Vector2(at.x, at.z)
	for z in range(-4, 5):
		for x in range(-4, 5):
			var square := Vector2i(here.floor()) + Vector2i(x, z)
			var away := (Vector2(square) + Vector2(0.5, 0.5)).distance_to(here) - half
			if away < 3.0:
				_near[square] = minf(_near.get(square, INF), away)


## The cells in the order the water takes: [the cells, whether it ends in the sea, whether in
## another stream]. From where it reaches the sea back up to every spring.
func _trace(cells: Array[Vector2]) -> Array:
	var left := {}
	for at in cells:
		left[at] = true
	var next := {}  # cell -> the one it runs into
	var cost := {}
	var ends := cells.filter(_is_at_the_sea)
	for at: Vector2 in ends:
		cost[at] = 0.0
	while not left.is_empty():
		if left.keys().all(func(at: Vector2) -> bool: return at not in cost):
			# Cut off from the sea, by a hill on top of it. It ends where it's lowest.
			var lowest: Vector2 = left.keys()[0]
			for at: Vector2 in left:
				if _height(at) < _height(lowest):
					lowest = at
			cost[lowest] = 0.0
		var here := Vector2.INF
		for at: Vector2 in left:
			if at in cost and (here == Vector2.INF or cost[at] < cost[here]):
				here = at
		left.erase(here)
		for beside in _beside(here):
			var there: float = cost[here] + here.distance_to(beside)
			if beside in left and there < cost.get(beside, INF):
				cost[beside] = there
				next[beside] = here
	var is_fed := {}
	for at: Vector2 in next:
		is_fed[next[at]] = true
	var springs := cells.filter(func(at: Vector2) -> bool: return at not in is_fed)
	springs.sort_custom(func(a: Vector2, b: Vector2) -> bool: return cost[a] > cost[b])
	var ways := []
	var is_taken := {}
	for spring: Vector2 in springs:
		var way: Array[Vector2] = [spring]
		while way[-1] in next and way[-1] not in is_taken:
			way.append(next[way[-1]])
		var joins: bool = way[-1] in is_taken
		if joins and way.size() - 1 < LEAST_CELLS:
			continue
		for at in way:
			is_taken[at] = true
		ways.append([way, way[-1] in ends and not joins, joins])
	return ways


func _beside(at: Vector2) -> Array[Vector2]:
	var found: Array[Vector2] = []
	for z in [-1, 0, 1]:
		for x in [-1, 0, 1]:
			if x != 0 or z != 0:
				found.append(at + Vector2(x, z) * _cell)
	return found


func _is_at_the_sea(at: Vector2) -> bool:
	return _beside(at).any(func(one: Vector2) -> bool: return one.length() >= _radius)


func _line(way: Array[Vector2], ends_in_sea: bool, into: Line) -> Line:
	var line := Line.new()
	line.ends_in_sea = ends_in_sea
	line.into = into
	var meets := Vector3.ZERO
	if into:
		# The other one bends away from its cells, so it ends where that really runs.
		var mouth := way[-1]
		meets = into.points[0]
		for point in into.points:
			var closer := mouth.distance_to(Vector2(point.x, point.z))
			if closer < mouth.distance_to(Vector2(meets.x, meets.z)):
				meets = point
		way[-1] = Vector2(meets.x, meets.z)
	var flat := _smooth(way)
	if ends_in_sea:
		var out := flat[-1].normalized()
		for further in INTO_SEA:
			flat.append(out * (maxf(flat[-1].length(), _radius - 0.5) + further * 0.5))
	flat = _even(flat)
	var banks := PackedFloat32Array()
	for i in flat.size():
		banks.append(_height(flat[i]))
	# Even, and never uphill.
	for turn in 6:
		var before := banks.duplicate()
		for i in range(1, banks.size() - 1):
			banks[i] = (before[i - 1] + before[i] * 2.0 + before[i + 1]) / 4.0
	for i in range(1, banks.size()):
		banks[i] = minf(banks[i], banks[i - 1])
	if into:
		for i in range(maxi(banks.size() - MEETS_OVER, 0), banks.size()):
			var share := 1.0 - (banks.size() - 1.0 - i) / MEETS_OVER
			banks[i] = lerpf(banks[i], meets.y + BANK, share)
	for i in flat.size():
		line.points.append(Vector3(flat[i].x, banks[i] - BANK, flat[i].y))
		line.half.append(_half(i * STEP, (flat.size() - 1) * STEP))
	return line


## Half of how wide it is, so far along: a round pool, then narrow, then wider and wider.
func _half(along: float, whole: float) -> float:
	var run := lerpf(NARROW, WIDE, smoothstep(0.0, 1.0, along / maxf(whole, 24.0)))
	var pool := POOL * sqrt(maxf(1.0 - pow(1.0 - minf((along + 0.12) / POOL, 1.0), 2.0), 0.0))
	return lerpf(pool, run, smoothstep(POOL, POOL_ENDS, along))


## The cells' middles as a line that bends softly. It wanders a little where it runs straight.
func _smooth(way: Array[Vector2]) -> PackedVector2Array:
	var bent := PackedVector2Array(way)
	for i in range(1, way.size() - 1):
		var aside := (way[i + 1] - way[i - 1]).orthogonal().normalized()
		bent[i] += aside * sin(way[i].x * 0.83 + way[i].y * 0.61) * WANDERS
	for turn in 2:
		var before := bent.duplicate()
		for i in range(1, bent.size() - 1):
			bent[i] = (before[i - 1] + before[i] * 2.0 + before[i + 1]) / 4.0
	for turn in 3:
		var finer := PackedVector2Array([bent[0]])
		for i in bent.size() - 1:
			finer.append(bent[i].lerp(bent[i + 1], 0.25))
			finer.append(bent[i].lerp(bent[i + 1], 0.75))
		finer.append(bent[-1])
		bent = finer
	return bent


## The same line with a point every half metre.
func _even(line: PackedVector2Array) -> PackedVector2Array:
	var even := PackedVector2Array([line[0]])
	var left := STEP
	for i in line.size() - 1:
		var from := line[i]
		var far := from.distance_to(line[i + 1])
		while far >= left:
			from = from.move_toward(line[i + 1], left)
			even.append(from)
			far -= left
			left = STEP
		left -= far
	if even.size() < 2:
		even.append(even[0] + Vector2(STEP, 0.0))
	return even


func _height(at: Vector2) -> float:
	return _height_at.call(at.x, at.y)
