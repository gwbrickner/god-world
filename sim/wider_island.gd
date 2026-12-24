extends RefCounted
## A save from when the island was smaller (#728). One night the sea draws back: what they know lies
## in the middle of the new island, the old shore is a low meadow, and what stood there stands at
## the new one, in the same direction. The ground does its own part, see ground.gd.

const Ground := preload("res://ground.gd")
const Place := preload("res://place.gd")

## What belongs to the shore.
const AT_THE_SHORE := ["fishing_spot", "shell_beach", "wreck"]

const LINE := "The sea drew back, and the island is wider than anybody remembers"

## A stream goes on to the new sea in soft bends: this far to either side, and a whole bend takes so
## many metres.
const BEND := 2.0
const BEND_EVERY := 18.0
const STEP := 1.0


## How many cells a side the ground of a save has, or 0 if it has none.
static func side_of(saved: Dictionary) -> int:
	var heights: String = saved.get("ground", {}).get("heights", "")
	return roundi(sqrt(Marshalls.base64_to_raw(heights).size() / 4.0))


static func is_for(saved: Dictionary) -> bool:
	var side := side_of(saved)
	return side > 0 and side < Ground.SIZE


## The save as it would be on the wider island: what's at the shore has moved with whoever is there,
## and cells have the numbers of the wider ground.
static func convert(old: Dictionary, radius: float) -> Dictionary:
	var saved := old.duplicate(true)
	var side := side_of(saved)
	var out := radius - side * Ground.CELL / 2.0
	var moved := {}
	for row: Dictionary in saved["entities"]:
		if row["kind"] == "place" and row["id"] in AT_THE_SHORE:
			var state: Dictionary = row["state"]
			var by := Vector2(state["x"], state["z"]).normalized() * out
			state["x"] += by.x
			state["z"] += by.y
			moved[row["id"]] = by
	for row: Dictionary in saved["entities"]:
		if row["kind"] == "villager":
			_move(row["state"], moved)
	var flood: Dictionary = saved.get("floods", {})
	if "cells" in flood:
		flood["cells"] = flood["cells"].map(func(c: float) -> int: return cell_from(int(c), side))
	for one: Dictionary in saved.get("terraform", {}).get("growing", []):
		var cells := {}
		for c: String in one["cells"]:
			cells[str(cell_from(int(c), side))] = one["cells"][c]
		one["cells"] = cells
	return saved


## Whoever is at a place that moves goes with it. Who's on the way there stops and thinks again.
static func _move(villager: Dictionary, moved: Dictionary) -> void:
	if villager.get("destination", "") in moved:
		villager.merge({"destination": "", "path": [], "arrival_tick": 0}, true)
	elif villager.get("place", "") in moved:
		var by: Vector2 = moved[villager["place"]]
		villager["position"] = [villager["position"][0] + by.x, villager["position"][1] + by.y]


## The number that a cell of a ground with `side` cells has in today's.
static func cell_from(old: int, side: int) -> int:
	var margin := (Ground.SIZE - side) / 2
	return (old / side + margin) * Ground.SIZE + old % side + margin


## Once everything is loaded: streams that ended in the old sea go on to the new one, and it's told.
static func settle(old: Dictionary, world: RefCounted) -> void:
	var side := side_of(old)
	var shore := side * Ground.CELL / 2.0
	for cell in Ground.COUNT:
		var spot := Ground.spot_of(cell)
		if world.ground.is_stream[cell] == 1 and spot.length() > shore - 1.5 * Ground.CELL:
			_lead_on(cell, shore, world)
	world.happenings.tell("wider", LINE, [], world, {"cause": "nature"})


## Always downhill, and around whatever stands in the way it just isn't dug.
static func _lead_on(from: int, shore: float, world: RefCounted) -> void:
	var way := Ground.spot_of(from).normalized()
	var lowest: int = world.ground.heights[from]
	var cells: Array[int] = []
	var gone := 0.0
	while shore + gone < world.island_radius:
		var aside := way.orthogonal() * sin(gone / BEND_EVERY * TAU) * BEND
		var cell := Ground.cell_of(way * (shore + gone) + aside)
		gone += STEP
		if cell < 0 or cell in cells or _is_taken(Ground.spot_of(cell), world):
			continue
		lowest = mini(lowest, world.ground.heights[cell])
		world.ground.heights[cell] = lowest
		world.ground.is_stream[cell] = 1
		cells.append(cell)
	world.ground.set_water(cells, true)


static func _is_taken(spot: Vector2, world: RefCounted) -> bool:
	return world.entities_of("place").any(
		func(place: Place) -> bool: return spot.distance_to(place.position) < place.radius + 1.0
	)
