extends Node3D
## Low tide: the sea goes back some metres and leaves wet sand, small pools and what lies on its
## ground. The sim says at once that it's low. Here the water takes its time.
##
##   add_child(tide)
##   tide.strew([beach], 48.0, height_at, sea_level)  # again when the coast has changed
##   tide.show_tide(true, at_once)   # when the snapshot says so
##   tide.pass_time(delta)           # with every frame, in real seconds
##   sea.position.y = its_usual_height - tide.drop()
##   materials.lay_bare(tide.drop())
##
## `height_at` is the ground as it's drawn: height_at.call(x, z). `at_once` is for somebody who
## comes while it's low, and for time that runs fast.

## How much lower the water stands, in metres. On this shore it's four metres farther out then.
const ModelSet := preload("res://client/look/model_set.gd")

const DROP := 0.5
## Real seconds until it's all the way out or in.
const TAKES := 60.0
## What lies there, and how much of it.
const KINDS := {"tide_shells": 0.42, "tide_weed": 0.36, "tide_stick": 0.10, "sea_star": 0.12}
const MOST := 80
const TRIES := 1500
## Most of it lies around a beach, and so much of the rest along the other shores.
const BEACH := 9.0
const ELSEWHERE := 0.45
## Not at the edge of the water, neither the high one nor the low one.
const FROM_HIGH := 0.05
const FROM_LOW := 0.07
## How far from the island's edge there's any, in and out, and how far apart they lie.
const COAST := Vector2(-6.0, 10.0)
const APART := 0.95
## From the middle of the island, where the node is.
const SEEN := 140.0

var _models: ModelSet
var _low := 0.0
var _goal := 0.0
var _lying: Array[MultiMeshInstance3D] = []


func _init(models: ModelSet) -> void:
	_models = models
	visible = false


## How much lower the sea stands now, in metres.
func drop() -> float:
	return DROP * smoothstep(0.0, 1.0, _low)


func show_tide(is_low: bool, at_once := false) -> void:
	_goal = float(is_low)
	if at_once:
		_low = _goal
	visible = _low > 0.0


## Returns whether the sea has moved.
func pass_time(seconds: float) -> bool:
	if _low == _goal:
		return false
	_low = move_toward(_low, _goal, seconds / TAKES)
	visible = _low > 0.0
	return true


## Lays things on the ground that the sea leaves. `edge` is the island's radius. They lie there
## all the time and only show while the water is out.
func strew(beaches: Array[Vector2], edge: float, height_at: Callable, sea: float) -> void:
	for node in _lying:
		node.queue_free()
	_lying.clear()
	var places := places_for(beaches, edge, height_at, sea)
	for kind: String in KINDS:
		_lay(kind, places[kind])


## Where each kind lies, always the same for the same coast.
static func places_for(
	beaches: Array[Vector2], edge: float, height_at: Callable, sea: float
) -> Dictionary:
	var random := RandomNumberGenerator.new()
	random.seed = 11
	var spots: Array[Vector2] = []
	var places := {}
	for kind: String in KINDS:
		places[kind] = [] as Array[Transform3D]
	for i in TRIES:
		if spots.size() == MOST:
			break
		var at := _try(beaches, edge, random)
		var deep: float = sea - height_at.call(at.x, at.y)
		if deep < FROM_HIGH or deep > DROP - FROM_LOW:
			continue
		if spots.any(func(one: Vector2) -> bool: return one.distance_to(at) < APART):
			continue
		spots.append(at)
		var turned := Basis(Vector3.UP, random.randf() * TAU)
		var size := random.randf_range(0.8, 1.25)
		var where := Vector3(at.x, sea - deep, at.y)
		places[_pick(random.randf())].append(Transform3D(turned.scaled(Vector3.ONE * size), where))
	return places


static func _try(beaches: Array[Vector2], edge: float, random: RandomNumberGenerator) -> Vector2:
	if beaches.is_empty() or random.randf() < ELSEWHERE:
		var far := edge + random.randf_range(COAST.x, COAST.y)
		return Vector2.from_angle(random.randf() * TAU) * far
	var beach := beaches[random.randi() % beaches.size()]
	return beach + Vector2.from_angle(random.randf() * TAU) * BEACH * sqrt(random.randf())


static func _pick(share: float) -> String:
	for kind: String in KINDS:
		share -= KINDS[kind]
		if share < 0.0:
			return kind
	return KINDS.keys()[0]


func _lay(kind: String, places: Array[Transform3D]) -> void:
	if places.is_empty():
		return
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _models.shared_mesh(kind)
	many.instance_count = places.size()
	for i in places.size():
		many.set_instance_transform(i, places[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.visibility_range_end = SEEN
	_lying.append(node)
	add_child(node)
