extends RefCounted
## What the god does to the land (#331, decision 0048): raises and lowers it, and plants forests.
## Only the ground's cells change. People walk on a flat map, so nobody ever gets stuck. Nothing
## changes under a place, a grave or a person, and the land slopes down to them. A hill takes some
## minutes to grow. The numbers are `terraform` in the config.

const Content := preload("res://content.gd")
const Ground := preload("res://ground.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const FOREST := "forest_1"
const GRAVE_RADIUS := 1.0

## A way for people around a forest, in metres.
const WAY_AROUND := 2.0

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


## Raises the land around a spot, or lowers it with `way` -1. Returns false if nothing there can
## change.
func shape(at: Vector2, way: int, world: RefCounted) -> bool:
	if not world.ground.is_made():
		return false
	var coming := _still_to_come()
	var cells := {}
	for cell: int in Ground.cells_within(at, _rules["radius"]):
		var change := _change(cell, at, way, coming.get(cell, 0), world)
		if change != 0:
			cells[cell] = change
	if cells.is_empty():
		return false
	for cell: int in cells:
		world.ground.trodden[cell] = 0
	_growing.append({"cells": cells, "minutes": 0})
	return true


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
	var share := 1.0 - smoothstep(0.0, _rules["radius"], spot.distance_to(at))
	share *= smoothstep(0.0, SLOPE, _room_around(spot, world))
	var height: int = world.ground.heights[cell] + coming
	var wanted := roundi(_rules["raise_by"] * share)
	if way > 0:
		return clampi(int(_rules["highest"]) - height, 0, wanted)
	return -clampi(height - int(_rules["lowest"]), 0, wanted)


## How far a spot is from everything that has to stay as it is, in metres.
func _room_around(spot: Vector2, world: RefCounted) -> float:
	var room := INF
	for place: Place in world.entities_of("place"):
		room = minf(room, spot.distance_to(place.position) - place.radius)
	for villager: Villager in world.entities_of("villager"):
		room = minf(room, spot.distance_to(villager.position))
	for grave: Dictionary in world.deaths.buried():
		room = minf(room, spot.distance_to(Vector2(grave["x"], grave["z"])) - GRAVE_RADIUS)
	return room - _rules["keep_off"]


## A new forest to cut wood in, like the first one. Returns it, or null without room.
func plant_forest(at: Vector2, world: RefCounted) -> Place:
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
	return world.entities_of("place").all(
		func(place: Place) -> bool:
			return at.distance_to(place.position) >= place.radius + radius + WAY_AROUND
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
