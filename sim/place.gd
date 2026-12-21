extends "res://entity.gd"
## A named place on the island with a solid round footprint, from
## content/places/. Positions are meters from the island center (x, z).

const Entity := preload("res://entity.gd")

var label := ""
var position := Vector2.ZERO
var radius := 0.0

## How many times as fast food spoils in a village that has this place. Below 1 for a
## drying rack.
var spoil_factor := 1.0

## In a store: item id -> the part of a unit that has spoiled so far, since only
## whole units go. See Stores.step().
var spoiling: Dictionary[String, float] = {}

## Activities villagers can do here, such as "eat" or "sleep".
var provides: Array[String] = []

## Whether villagers keep goods here.
var is_store := false

## Item id -> how many are here. Change it through stores.gd only.
var stock: Dictionary[String, int] = {}

## What villagers can gather here, as in content/places/. {} if nothing.
var resource := {}

## How much there is left to gather, with what has grown back so far. Only counts
## if the resource has an `amount`: without one it never runs out.
var left := 0.0


func setup(content: Dictionary) -> void:
	spoil_factor = content.get("spoil_factor", 1.0)
	label = content["label"]
	position = Vector2(content["x"], content["z"])
	radius = content["radius"]
	provides.assign(content["provides"])
	is_store = content.get("stores", false)
	resource = content.get("resource", {}).duplicate()
	_set_left(resource.get("amount", 0.0))


## The one of these places closest to a villager, or null. Settles them first, since
## it depends on where they really are.
static func nearest(places: Array, villager: Entity, world: RefCounted) -> Entity:
	villager.settle(world)
	var closest: Entity = null
	var shortest := INF
	for candidate: Entity in places:
		var distance: float = villager.position.distance_to(candidate.position)
		if distance < shortest:
			closest = candidate
			shortest = distance
	return closest


## Once a game day, at midnight, some of it grows back.
func step(world: RefCounted) -> void:
	if "regrow_per_day" in resource and world.calendar.minute_of_day(world.tick) == 0:
		_set_left(minf(left + resource["regrow_per_day"], resource["amount"]))


## Whether there's at least one more to gather.
func has_some() -> bool:
	return not resource.is_empty() and ("amount" not in resource or left >= 1.0)


## Someone gathered one. Returns false if there wasn't any.
func take_one() -> bool:
	if not has_some():
		return false
	if "amount" in resource:
		_set_left(left - 1.0)
	return true


func save_state() -> Dictionary:
	return {
		"label": label,
		"x": position.x,
		"z": position.y,
		"radius": radius,
		"provides": provides,
		"stores": is_store,
		"stock": stock,
		"resource": resource,
		"left": left,
		"spoil_factor": spoil_factor,
		"spoiling": spoiling,
	}


func load_state(state: Dictionary) -> void:
	setup(state)
	stock.clear()
	for item: String in state.get("stock", {}):  # new in #186
		stock[item] = int(state["stock"][item])
	_set_left(state.get("left", left))  # new in #190
	for item: String in state.get("spoiling", {}):  # new in #202
		set_spoiling(item, state["spoiling"][item])


## As a 32-bit float, like `left`.
func set_spoiling(item: String, value: float) -> void:
	spoiling[item] = PackedFloat32Array([value])[0]


## As a 32-bit float, so that it's exactly the same after a save and load.
func _set_left(value: float) -> void:
	left = PackedFloat32Array([value])[0]
