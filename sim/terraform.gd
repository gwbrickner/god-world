extends RefCounted
## What the god does to the land (#331, decision 0048): raises and lowers it, carves streams, and
## plants forests.
## Only the ground's cells change. People walk on a flat map, so nobody ever gets stuck. Nothing
## changes under a place, a grave or a person, and the land slopes down to them. A hill takes some
## minutes to grow. People wade through a stream, so nobody is ever cut off, and raising the land
## over it fills it again. The numbers are `terraform` in the config.

const Content := preload("res://content.gd")
const Ground := preload("res://ground.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")
const WildPlanting := preload("res://wild_planting.gd")

const FOREST := "forest_1"
const GRAVE_RADIUS := 1.0

## A way for people around a forest, in metres.
const WAY_AROUND := 2.0

## A stream takes a way that's so many metres longer rather than one that's a metre uphill.
const UPHILL := 20.0
const SEA := -1

## A field has its water from a stream this close, in metres.
const BESIDE := 4.0

## From what stays as it is up to the full change, in metres.
const SLOPE := 4.0

## Each is a hill or a hollow on its way: {cells: {cell: how much in all}, minutes}, where
## `minutes` counts up.
var _growing: Array[Dictionary] = []
var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["terraform"]


## Once a tick.
func step(world: RefCounted) -> void:
	if _growing.is_empty():
		return
	for one in _growing:
		one["minutes"] += 1
		for cell: int in one["cells"]:
			var whole: int = one["cells"][cell]
			world.ground.heights[cell] += (
				_so_far(whole, one["minutes"]) - _so_far(whole, one["minutes"] - 1)
			)
	world.ground.version += 1
	_growing = _growing.filter(func(one: Dictionary) -> bool: return one["minutes"] < _takes())


func _takes() -> int:
	return maxi(int(_rules["minutes"]), 1)


## Whole centimetres, so that it ends exactly where it should.
func _so_far(whole: int, minutes: int) -> int:
	return roundi(whole * minutes / float(_takes()))


## Raises the land around a spot, or lowers it with `way` -1. Returns how much of it can change,
## from 0 to 1 for all of it.
func shape(at: Vector2, way: int, world: RefCounted) -> float:
	if not world.ground.is_made():
		return 0.0
	var coming := _still_to_come()
	var cells := {}
	var asked := 0.0
	var changed := 0.0
	for cell: int in Ground.cells_within(at, _rules["radius"]):
		var change := _change(cell, at, way, coming.get(cell, 0), world)
		asked += _rules["raise_by"] * _towards_the_edge(cell, at)
		changed += absi(change)
		if change != 0:
			cells[cell] = change
	if cells.is_empty():
		return 0.0
	var filled: Array[int] = []
	for cell: int in cells:
		world.ground.trodden[cell] = 0
		if way > 0 and world.ground.is_stream[cell]:
			filled.append(cell)
	if not filled.is_empty():
		set_stream(filled, false, world)
	_growing.append({"cells": cells, "minutes": 0})
	return clampf(changed / asked, 0.0, 1.0)


## A building began here, on land that was levelled for it. A hill that's still growing goes no
## further under it, and slopes down to it.
func keep_flat(at: Vector2, radius: float) -> void:
	var around := Ground.cells_within(at, radius + SLOPE)
	for one in _growing:
		for cell in around:
			if cell in one["cells"]:
				var beyond := Ground.spot_of(cell).distance_to(at) - radius
				one["cells"][cell] = roundi(one["cells"][cell] * smoothstep(0.0, SLOPE, beyond))


## A stream from a spot to the sea, one cell wide and always downhill: where the land is in the way,
## it cuts in. It goes around everything that has to stay as it is. Returns "" or why it can't.
func carve(at: Vector2, world: RefCounted) -> String:
	var from := Ground.cell_of(at)
	if not world.ground.is_made() or not _is_open(from, world):
		return "Something stands there, or it's the sea."
	if world.ground.is_stream[from]:
		return "There's a stream already."
	var way := _way_to_the_sea(from, world)
	if way.is_empty():
		return "It finds no way to the sea from there."
	var lowest: int = world.ground.heights[from]
	for cell in way:
		lowest = mini(lowest, world.ground.heights[cell])
		world.ground.heights[cell] = lowest
	set_stream(way, true, world)
	return ""


## The cheapest way over open cells, to the sea or to another stream.
func _way_to_the_sea(from: int, world: RefCounted) -> Array[int]:
	var cost := {from: 0.0}
	var came := {}
	var edge: Array[int] = [from]
	var is_done := {}
	while not edge.is_empty():
		var here := edge[0]
		for cell in edge:
			if cost[cell] < cost[here] or cost[cell] == cost[here] and cell < here:
				here = cell
		edge.erase(here)
		is_done[here] = true
		for next: int in _around(here):
			if next == SEA or Ground.spot_of(next).length() >= world.island_radius:
				return _back(here, came)
			if world.ground.is_stream[next]:
				return _back(here, came)
			if next in is_done or not _is_open(next, world):
				continue
			var up := maxi(world.ground.heights[next] - world.ground.heights[here], 0) / 100.0
			var there: float = (
				cost[here] + Ground.spot_of(here).distance_to(Ground.spot_of(next)) + up * UPHILL
			)
			if there < cost.get(next, INF):
				cost[next] = there
				came[next] = here
				if next not in edge:
					edge.append(next)
	return []


static func _back(last: int, came: Dictionary) -> Array[int]:
	var way: Array[int] = [last]
	while way[0] in came:
		way.push_front(came[way[0]])
	return way


## The eight cells around one, or SEA for one outside the grid.
static func _around(cell: int) -> Array[int]:
	var found: Array[int] = []
	var spot := Ground.spot_of(cell)
	for dz in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			if dx != 0 or dz != 0:
				found.append(Ground.cell_of(spot + Vector2(dx, dz) * Ground.CELL))
	return found


## Whether a stream may run there. People step aside by themselves, so they don't count.
func _is_open(cell: int, world: RefCounted) -> bool:
	if cell < 0:
		return false
	var spot := Ground.spot_of(cell)
	if spot.length() >= world.island_radius:
		return false
	var off: float = _rules["keep_off"]
	if world.deaths.has_grave(spot, off + GRAVE_RADIUS):
		return false
	return world.entities_of("place").all(
		func(place: Place) -> bool: return spot.distance_to(place.position) >= place.room() + off
	)


## Makes cells a stream, or takes them out of one.
static func set_stream(cells: Array[int], is_there: bool, world: RefCounted) -> void:
	for cell in cells:
		world.ground.is_stream[cell] = int(is_there)
		world.ground.trodden[cell] = 0
	world.ground.set_water(cells, is_there)


## Whether a stream runs within so many metres. Nothing gets built there.
static func has_stream(at: Vector2, within: float, world: RefCounted) -> bool:
	if not world.ground.is_made():
		return false
	return Ground.cells_within(at, within).any(
		func(cell: int) -> bool: return world.ground.is_stream[cell] == 1
	)


## What a dry day costs a field, as a share of the usual: less beside a stream.
func drought_left(field: Place, world: RefCounted) -> float:
	var is_beside: bool = has_stream(field.position, field.radius + BESIDE, world)
	return _rules["stream_helps"] if is_beside else 1.0


## What's still on its way for each cell, so that two uses at once don't go past the limits.
func _still_to_come() -> Dictionary:
	var coming := {}
	for one in _growing:
		for cell: int in one["cells"]:
			var whole: int = one["cells"][cell]
			coming[cell] = coming.get(cell, 0) + whole - _so_far(whole, one["minutes"])
	return coming


## In centimetres, for one cell. The most in the middle, and less towards the edge and towards
## whatever has to stay as it is.
func _change(cell: int, at: Vector2, way: int, coming: int, world: RefCounted) -> int:
	var spot := Ground.spot_of(cell)
	if spot.length() >= world.island_radius:
		return 0  # the sea
	var share := _towards_the_edge(cell, at)
	share *= smoothstep(0.0, SLOPE, _room_around(spot, world))
	var height: int = world.ground.heights[cell] + coming
	var wanted := roundi(_rules["raise_by"] * share)
	if way > 0:
		return clampi(int(_rules["highest"]) - height, 0, wanted)
	return -clampi(height - int(_rules["lowest"]), 0, wanted)


## 1 in the middle and 0 at the edge.
func _towards_the_edge(cell: int, at: Vector2) -> float:
	return 1.0 - smoothstep(0.0, _rules["radius"], Ground.spot_of(cell).distance_to(at))


## How far a spot is from everything that has to stay as it is, in metres.
func _room_around(spot: Vector2, world: RefCounted) -> float:
	var room := INF
	for place: Place in world.entities_of("place"):
		room = minf(room, spot.distance_to(place.position) - place.room())
	for villager: Villager in world.entities_of("villager"):
		room = minf(room, spot.distance_to(villager.position))
	for grave: Dictionary in world.deaths.buried():
		room = minf(room, spot.distance_to(Vector2(grave["x"], grave["z"])) - GRAVE_RADIUS)
	return room - _rules["keep_off"]


## A new forest to cut wood in, like the first one. Returns it, or null without room.
func plant_forest(at: Vector2, world: RefCounted) -> Place:
	var wood := world.entities.get(FOREST) as Place
	if wood != null and not wood.wild.is_empty():  # trees instead of a place (#727)
		return wood if WildPlanting.plant_wood(at, int(_rules["forest_wood"]), world) else null
	var like := {}
	for content in Content.load_all("places"):
		if content["id"] == FOREST:
			like = content.duplicate(true)
	if like.is_empty() or not _has_room(at, like["radius"], world):
		return null
	if world.deaths.has_grave(at, like["radius"] + GRAVE_RADIUS):
		return null
	var number := 2
	while "forest_%d" % number in world.entities:
		number += 1
	var share: float = _rules["forest_wood"] / float(like["resource"]["amount"])
	like["label"] = "%s %d" % [like["label"], number]
	like["x"] = at.x
	like["z"] = at.y
	like["resource"]["amount"] = float(_rules["forest_wood"])  # as it is after a load
	like["resource"]["regrow_per_day"] *= share
	var forest: Place = world.spawn("place", "forest_%d" % number)
	forest.setup(like)
	for villager: Villager in world.entities_of("villager"):
		villager.make_way(world)
	return forest


static func _has_room(at: Vector2, radius: float, world: RefCounted) -> bool:
	if at.length() + radius + WAY_AROUND > world.island_radius:
		return false
	if has_stream(at, radius, world):
		return false
	for gift: Dictionary in world.powers.gifts:  # nobody could reach it in there
		if at.distance_to(Vector2(gift["x"], gift["z"])) < radius + WAY_AROUND:
			return false
	return world.entities_of("place").all(
		func(place: Place) -> bool:
			return at.distance_to(place.position) >= place.room() + radius + WAY_AROUND
	)


func save_state() -> Dictionary:
	return {"growing": _growing.duplicate(true)}


func load_state(saved: Dictionary) -> void:
	_growing.clear()
	for one: Dictionary in saved.get("growing", []):
		var cells := {}
		for cell: String in one["cells"]:
			cells[int(cell)] = int(one["cells"][cell])
		_growing.append({"cells": cells, "minutes": int(one["minutes"])})
