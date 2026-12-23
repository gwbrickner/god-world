class_name Streams
extends RefCounted
## Where the streams run. The sim only says which cells of its grid are a stream. This makes smooth
## lines of them, each from its spring down to the sea or into another stream, and digs their beds
## into the ground. StreamWater draws what's in them.
##
##   var streams := Streams.new(cells, 2.0, height_at, island_radius)
##   height = streams.dug(Vector2(x, z), height)   # for every point of the ground
##   if streams.off(Vector2(x, z)) < 0.5: ...      # nothing grows here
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
## Less of a difference than this between two heights, in metres, is level.
const LEVEL := 0.05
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

	## Whether a hill cuts it off from the sea: then it runs into a pool.
	func is_cut_off() -> bool:
		return not ends_in_sea and into == null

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
## Square of one metre -> the pieces of the lines around it, each a line's number and a point's.
var _near: Dictionary[Vector2i, Array] = {}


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
	for number in lines.size():
		for i in lines[number].points.size() - 1:
			_remember(number, i)


## How far it is from there to the water's edge, below 0 in the water. INF for more than two metres.
## Nothing grows and nobody sits closer than 0.5.
func off(at: Vector2) -> float:
	var found := _closest(at)
	return found[0] if found else INF


## How high the ground is there with the beds in it, if it's `natural` without.
func dug(at: Vector2, natural: float) -> float:
	var found := _closest(at)
	if not found or found[0] >= BLENDS_TO:
		return natural
	var beyond: float = found[0]
	var bed := DEEP * (1.0 - smoothstep(-0.35 * found[2], LEVEL_TO, beyond))
	return lerpf(found[1] + BANK, natural, smoothstep(LEVEL_TO, BLENDS_TO, beyond)) - bed


## The water that's closest: how far off its edge is, how high it lies and half of how wide it is.
## Empty when there's none near.
func _closest(at: Vector2) -> Array:
	var best := []
	for piece: Vector2i in _near.get(Vector2i(at.floor()), []):
		var line := lines[piece.x]
		var from := line.points[piece.y]
		var to := line.points[piece.y + 1]
		var flat := Vector2(from.x, from.z)
		var spot := Geometry2D.get_closest_point_to_segment(at, flat, Vector2(to.x, to.z))
		var half := line.half[piece.y]
		var away := at.distance_to(spot) - half
		if not best or away < best[0]:
			best = [away, lerpf(from.y, to.y, flat.distance_to(spot) / STEP), half]
	return best


func _remember(line: int, i: int) -> void:
	var reach := Vector2.ONE * (BLENDS_TO + lines[line].half[i] + STEP)
	var at := Vector2(lines[line].points[i].x, lines[line].points[i].z)
	var low := Vector2i((at - reach).floor())
	var high := Vector2i((at + reach).floor())
	for z in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			_near.get_or_add(Vector2i(x, z), []).append(Vector2i(line, i))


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
			# Cut off from the sea, by a hill on top of it. It ends where it's lowest, and closest
			# to the sea where it's level.
			var lowest: Vector2 = left.keys()[0]
			for at: Vector2 in left:
				var lower := _height(lowest) - _height(at)
				if lower > LEVEL or (lower > -LEVEL and at.length() > lowest.length()):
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
		# The last cells of a stream can all lie at the sea. It runs out only once.
		if (
			way.size() == 1
			and _beside(spring).any(func(at: Vector2) -> bool: return at in is_taken)
		):
			continue
		# One cell that a hill has left over is no stream.
		if way.size() < LEAST_CELLS and way[-1] not in ends:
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
		var whole := (flat.size() - 1) * STEP
		var along := i * STEP
		line.half.append(_half(minf(along, whole - along) if line.is_cut_off() else along, whole))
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
