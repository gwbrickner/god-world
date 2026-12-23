extends Node3D
## A place where people cut wood: single trees and bushes inside its circle, always the same
## ones for the same place. As the wood goes down, more and more of the trees are stumps.

const PlacedModel := preload("res://client/placed_model.gd")

const TREES := 14
## Big oaks grow into each other, and from above that's one dark ball.
const OAK := "old_oak"
const MOST_OAKS := 4
const BUSHES := 7
## How far apart trunks are, and how far a bush is from anything, in metres.
const TREE_ROOM := 2.3
const BUSH_ROOM := 1.2
## Trunks stay this far inside the circle, because people walk around it.
const EDGE := 0.7
const TRIES := 400
## From the middle of a trunk to its bark, half a metre up.
const TRUNKS := {"tree": 0.3, "tree_02": 0.15, "tree_03": 0.16, "old_oak": 0.47}
const TRUNK := 0.3
const SMALLEST := 0.9
const BIGGEST := 1.12
## How much they give in the wind, as in the look test.
const LAND_MOVES := 8.0
const TREE_SWAYS := 0.045
const BUSH_SWAYS := 0.05

var _trees: Array[PlacedModel] = []
var _trunks: Array[float] = []
var _stumps: Array[PlacedModel] = []
var _spots: Array[Vector2] = []
var _random := RandomNumberGenerator.new()
var _amount: float
var _size := AABB()


## `about` is its entry in models.json, and `load_model` gives the model of a file.
func _init(id: String, radius: float, about: Dictionary, load_model: Callable) -> void:
	_random.seed = id.hash()
	_amount = about.get("amount", 0.0)
	var kinds: Array = about["trees"].duplicate()
	var oaks := 0
	for tree in TREES:
		var spot := _free_spot(radius - EDGE, TREE_ROOM)
		if spot.is_finite():
			var file := _pick(kinds)
			_trees.append(_plant(file, spot, TREE_SWAYS, load_model))
			_trunks.append(TRUNKS.get(file, TRUNK) * _trees[-1].scale.x)
			oaks += int(file == OAK)
			if oaks == MOST_OAKS and kinds.size() > 1:
				kinds.erase(OAK)
			_stumps.append(_plant(_pick(about["stumps"]), spot, 0.0, load_model))
	for bush in BUSHES:
		var spot := _free_spot(radius - EDGE, BUSH_ROOM)
		if spot.is_finite():
			_plant(_pick(about["bushes"]), spot, BUSH_SWAYS, load_model)
	show_left(_amount)


func size() -> AABB:
	return _size


func show_left(count: float) -> void:
	var share := clampf(count / _amount, 0.0, 1.0) if _amount > 0.0 else 1.0
	var standing := ceili(share * _trees.size())
	for i in _trees.size():
		_trees[i].visible = i < standing
		_stumps[i].visible = i >= standing


## The trees that stand and the bushes, for a forest that shoots up.
func plants() -> Array[Node3D]:
	var found: Array[Node3D] = []
	for child in get_children():
		if child is PlacedModel and child.visible and child not in _stumps:
			found.append(child)
	return found


func standing() -> int:
	return _trees.filter(func(tree: PlacedModel) -> bool: return tree.visible).size()


## Where the trees are on the island that somebody can chop, by their number.
func trees() -> Dictionary[int, Vector2]:
	var found: Dictionary[int, Vector2] = {}
	for i in _trees.size():
		if _trees[i].visible:
			var there := transform * _trees[i].position
			found[i] = Vector2(there.x, there.z)
	return found


## Every tree it ever had, also the felled ones: where it is on the island and how thick.
func spots() -> Array:
	var found := []
	for i in _trees.size():
		var there := transform * _trees[i].position
		found.append([Vector2(there.x, there.z), _trunks[i]])
	return found


## How thick a tree's trunk is where the axe hits it, in metres.
func trunk(number: int) -> float:
	return _trunks[number]


func _pick(files: Array) -> String:
	return files[_random.randi() % files.size()]


func _plant(file: String, spot: Vector2, sways: float, load_model: Callable) -> PlacedModel:
	var model: PlacedModel = load_model.call(file)
	model.position = Vector3(spot.x, 0.0, spot.y)
	model.rotation.y = _random.randf() * TAU
	model.scale = Vector3.ONE * _random.randf_range(SMALLEST, BIGGEST)
	model.sway(sways)
	model.follow_land(LAND_MOVES)
	add_child(model)
	_size = _size.merge(model.transform * model.size())
	return model


## Somewhere inside the circle and away from the others, or infinity when it's full.
func _free_spot(radius: float, room: float) -> Vector2:
	for i in TRIES:
		var way := Vector2.from_angle(_random.randf() * TAU)
		var spot := way * sqrt(_random.randf()) * radius
		if _spots.all(func(other: Vector2) -> bool: return other.distance_to(spot) >= room):
			_spots.append(spot)
			return spot
	return Vector2.INF
