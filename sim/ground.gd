extends RefCounted
## The ground under the island (#381, decision 0053): one grid of cells, each with a height, how
## trodden it is, and whether it's water. Floods, worn paths and the app's hills all read it.
## People still walk on a flat map. Whole numbers only, so that a save has it exactly. The
## numbers are `ground` in the config.

const Ageing := preload("res://ageing.gd")
const Levelling := preload("res://levelling.gd")
const Place := preload("res://place.gd")

const SIZE := 120
const CELL := 2.0
const COUNT := SIZE * SIZE

## In centimetres.
const SEA := -100
const MOST_TRODDEN := 255

const MINUTES_PER_HOUR := 60

## Wetness goes in steps this small, so that a save has it exactly.
const WET_STEP := 1.0 / 1024.0

## Clients hear of a cell once it's this much more or less trodden.
const SEEN_FROM := 8

const WELL := "well"

## How often a new world rolls its hills before it takes what it has.
const MOST_ROLLS := 20

## A field is about 6 by 6 metres, with room around it.
const CELLS_PER_FIELD := 16

## Fields go within about this far of the middle, in metres.
const NEAR_MIDDLE := 36.0

var heights := PackedInt32Array()
var trodden := PackedByteArray()
var is_water := PackedByteArray()  # 0 or 1
var is_stream := PackedByteArray()  # 0 or 1: water that stays when a flood goes (terraform.gd)

## Goes up whenever something in it changed, so that a client server knows when to look.
var version := 0

## How wet it is, 0 to 1. Mud slows whoever walks off the trodden ways.
var wet := 0.0

## How fast people get through a stream, as a share of their usual speed. World sets it.
var wade := 1.0

## Whether every building stands on level ground. Not in a world from before #658, where the slope
## around one could bury part of another.
var is_flat := false

## The ground of a save from before the island was wider (#728), until make() has put it in the
## middle of the new one: `heights`, `trodden`, `water` and `stream`, and how many cells a side.
var _old := {}

var _rules: Dictionary
var _mud: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["ground"]
	_mud = config["mud"]


func is_made() -> bool:
	return heights.size() == COUNT


## Rolls the hills for a world that has its places. Rolls again when the fields wouldn't have
## enough high ground near the middle. Also for a world from before there was any.
func make(world: RefCounted) -> void:
	for roll in MOST_ROLLS:
		_roll_hills(roll, world)
		if _count_high_near_middle() >= _rules["field_room"] * CELLS_PER_FIELD:
			break
	Levelling.flatten_buildings(world, self)
	if not _old.is_empty():
		_put_back_the_old()


func _roll_hills(roll: int, world: RefCounted) -> void:
	heights.resize(COUNT)
	trodden.resize(COUNT)
	is_water.resize(COUNT)
	is_stream.resize(COUNT)
	is_stream.fill(0)
	var noise := FastNoiseLite.new()
	noise.seed = int(Ageing.roll("ground", "hills %d" % roll, world) * 1000000.0)
	noise.frequency = 1.0 / _rules["hill_size"]
	noise.fractal_octaves = 2
	var radius: float = world.island_radius
	for cell in COUNT:
		var spot := spot_of(cell)
		var inland := radius - spot.length()
		if inland <= 0.0:
			heights[cell] = SEA
			is_water[cell] = 1
			continue
		is_water[cell] = 0
		var hill: float = (noise.get_noise_2dv(spot) + 1.0) / 2.0 * _rules["hills"]
		heights[cell] = roundi(hill * clampf(inland / _rules["beach"], 0.0, 1.0))
	for place: Place in world.entities_of("place"):
		if place.id != WELL:
			Levelling.around(place.position, place.radius, [], self)
	var middle := world.entities.get(WELL) as Place
	if middle != null:  # last, so that it's one level around it
		Levelling.around(middle.position, _rules["level_radius"], [], self)
	version += 1


## What they know stays as it is, cell by cell, up to the old beach. There it goes over into the new
## land, and where the sea was is land now.
func _put_back_the_old() -> void:
	var side: int = _old["side"]
	var shore := side * CELL / 2.0
	for old_cell in side * side:
		var spot := Vector2(old_cell % side + 0.5, old_cell / side + 0.5) * CELL
		spot -= Vector2(shore, shore)
		var cell := cell_of(spot)
		var inland := shore - spot.length()
		if cell < 0 or inland <= 0.0:
			continue
		var share := clampf(inland / _rules["beach"], 0.0, 1.0)
		heights[cell] = roundi(lerpf(heights[cell], _old["heights"][old_cell], share))
		trodden[cell] = _old["trodden"][old_cell]
		is_water[cell] = _old["water"][old_cell]
		is_stream[cell] = _old["stream"][old_cell]
	_old = {}
	version += 1


func _count_high_near_middle() -> int:
	var count := 0
	for cell in COUNT:
		if spot_of(cell).length() <= NEAR_MIDDLE and heights[cell] >= _rules["high_from"]:
			count += 1
	return count


## Someone walks this way. All of it counts now, whatever happens on the way.
func tread(from: Vector2, path: PackedVector2Array) -> void:
	if not is_made():
		return
	for cell in _cells_on(from, path):
		if not is_water[cell]:
			trodden[cell] = mini(trodden[cell] + int(_rules["per_walk"]), MOST_TRODDEN)


## How fast someone is on this way, as a share of the usual. Settled when they set off, so that
## both levels of detail agree.
func footing(from: Vector2, path: PackedVector2Array) -> float:
	if not is_made():
		return 1.0
	var way := _cells_on(from, path)
	if way.is_empty():
		return 1.0
	var off := 0
	var wades := 0
	for cell in way:
		off += int(trodden[cell] < _mud["trodden_from"])
		wades += is_stream[cell]
	var slower: float = (1.0 - _mud["slowest"]) * wet * off / way.size()
	# Through a stream each cell takes them so many times as long.
	var longer: float = 1.0 + wades * (1.0 / wade - 1.0) / way.size()
	return snappedf((1.0 - slower) / longer, WET_STEP)


## The cells someone crosses, each time they enter one.
static func _cells_on(from: Vector2, path: PackedVector2Array) -> Array[int]:
	var found: Array[int] = []
	var at := from
	for point in path:
		var steps := maxi(ceili(at.distance_to(point) / CELL), 1)
		for i in steps:
			var cell := cell_of(at.lerp(point, (i + 0.5) / steps))
			if cell >= 0 and (found.is_empty() or found[-1] != cell):
				found.append(cell)
		at = point
	return found


## The dry land that's lower than this, without what buildings stand on.
func low_cells(below: float, world: RefCounted) -> Array[int]:
	var found: Array[int] = []
	var buildings: Array = world.entities_of("place").filter(
		func(place: Place) -> bool:
			var is_house: bool = place.is_store or not place.provides.is_empty()
			return place.crop.is_empty() and (is_house or not place.building.is_empty())
	)
	for cell in COUNT:
		if is_water[cell] or heights[cell] >= below:
			continue
		var spot := spot_of(cell)
		if not buildings.any(
			func(place: Place) -> bool: return spot.distance_to(place.position) <= place.radius
		):
			found.append(cell)
	return found


func set_water(cells: Array[int], is_under: bool) -> void:
	for cell in cells:
		is_water[cell] = int(is_under or is_stream[cell] == 1)
	version += 1


## Once a tick, after the weather. Every hour it gets wetter or dries, and at midnight all paths
## fade a little.
func step(world: RefCounted) -> void:
	if not is_made():
		return
	if world.tick % MINUTES_PER_HOUR == 0 and _mud["on"]:
		var is_raining: bool = world.weather.kind() in ["rain", "storm"]
		var change: float = _mud["per_rain_hour"] if is_raining else -_mud["dry_per_hour"]
		wet = clampf(snappedf(wet + change, WET_STEP), 0.0, 1.0)
	if world.calendar.minute_of_day(world.tick) != 0:
		return
	for cell in COUNT:
		if trodden[cell] > 0:
			var less := maxi(roundi(trodden[cell] * _rules["fade_per_day"]), 1)
			trodden[cell] = maxi(trodden[cell] - less, 0)
	version += 1


static func spot_of(cell: int) -> Vector2:
	var half := SIZE / 2.0
	return Vector2(cell % SIZE + 0.5 - half, cell / SIZE + 0.5 - half) * CELL


## -1 outside the grid.
static func cell_of(spot: Vector2) -> int:
	var x := floori(spot.x / CELL + SIZE / 2.0)
	var z := floori(spot.y / CELL + SIZE / 2.0)
	return z * SIZE + x if x >= 0 and z >= 0 and x < SIZE and z < SIZE else -1


## In centimetres.
func height_at(spot: Vector2) -> int:
	var cell := cell_of(spot)
	return SEA if cell < 0 or not is_made() else heights[cell]


func is_high(spot: Vector2) -> bool:
	return height_at(spot) >= _rules["high_from"]


static func cells_within(at: Vector2, radius: float) -> Array[int]:
	var found: Array[int] = []
	var reach := ceili(radius / CELL)
	for dz in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var cell := cell_of(at + Vector2(dx, dz) * CELL)
			if cell >= 0 and spot_of(cell).distance_to(at) <= radius:
				found.append(cell)
	return found


## All of it, as a client gets it first.
func describe() -> Dictionary:
	var water := []
	for cell in COUNT:
		if is_water[cell]:
			water.append(cell)
	return (
		{
			"size": SIZE,
			"cell": CELL,
			"heights": Array(heights),
			"trodden": Array(trodden),
			"water": water,
		}
		. merged(_streams_in(range(COUNT)))
	)


## Which of these cells are a stream that stays, as `streams`. The rest of the water is a flood.
func _streams_in(cells: Array) -> Dictionary:
	var found := cells.filter(func(cell: int) -> bool: return is_stream[cell] == 1)
	return {} if found.is_empty() else {"streams": found}


## What a client gets for changes_since().
func describe_changes(changed: Array) -> Dictionary:
	var cells := changed.map(func(one: Array) -> int: return one[0])
	return {"changed": changed}.merged(_streams_in(cells))


## The cells that look different from what a client has, as [cell, height, trodden, is it water].
func changes_since(other: RefCounted) -> Array:
	var changed := []
	for cell in COUNT:
		if (
			absi(trodden[cell] - other.trodden[cell]) >= SEEN_FROM
			or heights[cell] != other.heights[cell]
			or is_water[cell] != other.is_water[cell]
			or is_stream[cell] != other.is_stream[cell]
		):
			changed.append([cell, heights[cell], trodden[cell], is_water[cell] == 1])
	return changed


## What a client has once it got these changes, or everything.
func keep_for(client_ground: RefCounted, changed: Array) -> void:
	for one: Array in changed:
		client_ground.heights[one[0]] = one[1]
		client_ground.trodden[one[0]] = one[2]
		client_ground.is_water[one[0]] = int(one[3])
		client_ground.is_stream[one[0]] = is_stream[one[0]]


func copy() -> RefCounted:
	var same: RefCounted = get_script().new({"ground": _rules, "mud": _mud})
	same.heights = heights.duplicate()
	same.trodden = trodden.duplicate()
	same.is_water = is_water.duplicate()
	same.is_stream = is_stream.duplicate()
	return same


## As text for one row in the save. {} for a world that has none, as in some tests.
func save_state() -> Dictionary:
	if not is_made():
		return {}
	return {
		"heights": Marshalls.raw_to_base64(heights.to_byte_array()),
		"trodden": Marshalls.raw_to_base64(trodden),
		"water": Marshalls.raw_to_base64(is_water),
		"stream": Marshalls.raw_to_base64(is_stream),
		"wet": wet,
		"is_flat": is_flat,
	}


## {} for a world from before #381. It gets its hills from make().
func load_state(saved: Dictionary) -> void:
	heights.clear()
	trodden.clear()
	is_water.clear()
	is_stream.clear()
	is_flat = saved.get("is_flat", false)  # new in #658
	if saved.is_empty():
		return
	heights = Marshalls.base64_to_raw(saved["heights"]).to_int32_array()
	trodden = Marshalls.base64_to_raw(saved["trodden"])
	is_water = Marshalls.base64_to_raw(saved["water"])
	if "stream" in saved:  # new in #331
		is_stream = Marshalls.base64_to_raw(saved["stream"])
	is_stream.resize(heights.size())
	if heights.size() < COUNT:
		_old = {
			"side": roundi(sqrt(heights.size())),
			"heights": heights.duplicate(),
			"trodden": trodden.duplicate(),
			"water": is_water.duplicate(),
			"stream": is_stream.duplicate(),
		}
	wet = saved.get("wet", 0.0)  # new in #345
	version += 1
