extends "res://entity.gd"
## A dog or a goose (#347): one of the few animals that walk around. It has no needs and no
## routine. pets.gd and geese.gd say where it goes, and it walks there step by step at both
## levels of detail, so that both give the same world.

const DOG := "dog"
const GOOSE := "goose"

## As a share of how fast people walk.
const PACE := 1.2

var species := ""
var position := Vector2.ZERO

## For a dog: what it's called, and the id of whom it follows.
var name := ""
var owner := ""

var _path := PackedVector2Array()


func is_walking() -> bool:
	return not _path.is_empty()


## Sets off, if there's a way.
func go_to(spot: Vector2, world: RefCounted) -> void:
	_path = PackedVector2Array() if spot == position else world.find_path(position, spot)


func step(world: RefCounted) -> void:
	var distance: float = world.walk_speed * PACE
	while is_walking() and distance > 0.0:
		var left := position.distance_to(_path[0])
		if left > distance:
			position = position.move_toward(_path[0], distance)
			return
		position = _path[0]
		_path.remove_at(0)
		distance -= left


func save_state() -> Dictionary:
	return {
		"species": species,
		"x": position.x,
		"z": position.y,
		"name": name,
		"owner": owner,
		"path": Array(_path).map(func(point: Vector2) -> Array: return [point.x, point.y]),
	}


func load_state(state: Dictionary) -> void:
	species = state["species"]
	position = Vector2(state["x"], state["z"])
	name = state["name"]
	owner = state["owner"]
	_path.clear()
	for point: Array in state["path"]:
		_path.append(Vector2(point[0], point[1]))
