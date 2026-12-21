extends "res://entity.gd"
## One villager: who they are, how they're doing and where they're going.

const Entity := preload("res://entity.gd")

var name := ""
var family := ""
var house := ""  # id of the place they live in
var age := 0
var traits := {}  # trait id -> 0 to 1

## Need id -> 0 (desperate) to 100 (fully met). Change it with set_need() only.
var needs := {}
var position := Vector2.ZERO  # meters from the island center (x, z)

## Id of the place they're standing at, or "" while walking.
var place := ""

## Id of the place they're walking to, or "" when standing still.
var destination := ""

## What they've decided to do (see routine.gd), including on the way there.
var activity := "idle"

## Who they're talking to, and the tick the talk ends. "" and 0 otherwise.
var talk_partner := ""
var talk_until := 0

## While wandering, the tick they move on from where they stand. 0 until they
## get there.
var linger_until := 0

## Points still to walk through. The last one is where they'll stand.
var _path := PackedVector2Array()


func setup(content: Dictionary, starting_needs: Dictionary) -> void:
	name = content["name"]
	family = content["family"]
	house = content["house"]
	age = int(content["age"])
	traits = content["traits"].duplicate()
	needs = {}
	for id: String in starting_needs:
		set_need(id, starting_needs[id])


func step(world: RefCounted) -> void:
	_walk(world.walk_speed)


## Keeps the value between 0 and 100, and as a 32-bit float so that it's exactly
## the same after a save and load (see entity.gd).
func set_need(id: String, value: float) -> void:
	needs[id] = PackedFloat32Array([clampf(value, 0.0, 100.0)])[0]


## The activity they're busy with right now, or "" while walking to it.
func doing() -> String:
	return "" if is_walking() else activity


func start_talking(partner: Entity, until_tick: int) -> void:
	activity = "talk"
	talk_partner = partner.id
	talk_until = until_tick


func stop_talking() -> void:
	activity = "idle"
	talk_partner = ""
	talk_until = 0


## Sets off for a place. Returns false, and stays put, if there's no way there.
func walk_to(place_id: String, world: RefCounted) -> bool:
	if place_id == (destination if is_walking() else place):
		return true
	return _set_off(place_id, world.free_spot_at(place_id, position, self), world)


## Sets off to stand `distance` meters from someone who is standing still.
func walk_beside(other: RefCounted, distance: float, world: RefCounted) -> bool:
	var spot: Vector2 = world.free_spot_beside(other, distance, self)
	return spot.is_finite() and _set_off(other.place, spot, world)


func is_walking() -> bool:
	return not _path.is_empty()


## Where they stand, or will stand once they arrive.
func standing_spot() -> Vector2:
	return _path[-1] if is_walking() else position


func save_state() -> Dictionary:
	var path := []
	for point in _path:
		path.append([point.x, point.y])
	return {
		"name": name,
		"family": family,
		"house": house,
		"age": age,
		"traits": traits,
		"needs": needs,
		"position": [position.x, position.y],
		"place": place,
		"destination": destination,
		"path": path,
		"activity": activity,
		"talk_partner": talk_partner,
		"talk_until": talk_until,
		"linger_until": linger_until,
	}


func load_state(state: Dictionary) -> void:
	setup(state, state["needs"])
	position = Vector2(state["position"][0], state["position"][1])
	place = state["place"]
	destination = state["destination"]
	# Saves from before #17 don't have these.
	activity = state.get("activity", "idle")
	talk_partner = state.get("talk_partner", "")
	talk_until = int(state.get("talk_until", 0))
	linger_until = int(state.get("linger_until", 0))  # new in #68
	_path.clear()
	for point: Array in state["path"]:
		_path.append(Vector2(point[0], point[1]))


func _set_off(place_id: String, spot: Vector2, world: RefCounted) -> bool:
	var path: PackedVector2Array = world.find_path(position, spot)
	if path.is_empty():
		return false
	place = ""
	destination = place_id
	_path = path
	return true


func _walk(distance: float) -> void:
	while is_walking() and distance > 0.0:
		var leg := position.distance_to(_path[0])
		if leg > distance:
			position = position.move_toward(_path[0], distance)
			return
		position = _path[0]
		_path.remove_at(0)
		distance -= leg
		if not is_walking():
			place = destination
			destination = ""
