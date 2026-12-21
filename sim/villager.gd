extends "res://entity.gd"
## One villager: who they are, how they're doing and where they're going.

var name := ""
var family := ""
var house := ""  # id of the place they live in
var age := 0
var traits := {}  # trait id -> 0 to 1
var needs := {}  # need id -> 0 (desperate) to 100 (fully met)
var position := Vector2.ZERO  # meters from the island center (x, z)

## Id of the place they're standing at, or "" while walking.
var place := ""

## Id of the place they're walking to, or "" when standing still.
var destination := ""

## Points still to walk through. The last one is where they'll stand.
var _path := PackedVector2Array()


func setup(content: Dictionary, starting_needs: Dictionary) -> void:
	name = content["name"]
	family = content["family"]
	house = content["house"]
	age = int(content["age"])
	traits = content["traits"].duplicate()
	needs = starting_needs.duplicate()


func step(world: RefCounted) -> void:
	_walk(world.walk_speed)


## Sets off for a place. Returns false, and stays put, if there's no way there.
func walk_to(place_id: String, world: RefCounted) -> bool:
	if place_id == (destination if is_walking() else place):
		return true
	var spot: Vector2 = world.free_spot_at(place_id, position, self)
	var path: PackedVector2Array = world.find_path(position, spot)
	if path.is_empty():
		return false
	place = ""
	destination = place_id
	_path = path
	return true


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
	}


func load_state(state: Dictionary) -> void:
	setup(state, state["needs"])
	position = Vector2(state["position"][0], state["position"][1])
	place = state["place"]
	destination = state["destination"]
	_path.clear()
	for point: Array in state["path"]:
		_path.append(Vector2(point[0], point[1]))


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
