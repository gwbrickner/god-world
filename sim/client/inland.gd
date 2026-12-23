extends Node3D
## Water inland (#541): the streams that he carves, and floods. The sim says which cells are wet,
## hills.gd digs the beds, and the look is the artist's (look/stream_water.gd, flood_water.gd).
## This says when they're drawn again, and when water comes, rises and falls.

const FloodWater := preload("res://client/look/flood_water.gd")
const Hills := preload("res://client/hills.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const StreamWater := preload("res://client/look/stream_water.gd")
const ViewModel := preload("res://client/view_model.gd")
const Water := preload("res://client/look/water.gd")

## Rings around so many people who wade through a stream at once, and how thick their legs are
## together, for an adult. In a flood the water draws rings by itself.
const MOST_WADE := 16
const LEGS := 0.13
## Water that's less deep than this makes no rings, in metres.
const SHALLOW := 0.04

var stream: StreamWater
var flood: FloodWater

var _hills: Hills
var _rings: MultiMeshInstance3D
var _visit := -1  # the connection that it was drawn for
var _drawn := []  # what of the hills it was drawn for
var _cells := {}  # of the streams that are drawn


func _init(hills: Hills) -> void:
	_hills = hills


func use_library(library: ModelLibrary, water: Water) -> void:
	for old: Node in [stream, flood, _rings]:
		if old != null:
			old.queue_free()
	var palette := library.materials().palette
	stream = StreamWater.new(palette, library.model_set())
	flood = FloodWater.new(palette, library.model_set())
	add_child(stream)
	add_child(flood)
	var places: Array[Vector3] = []
	places.resize(MOST_WADE)
	var thick: Array[float] = []
	thick.resize(MOST_WADE)
	thick.fill(LEGS)
	_rings = water.rings(places, thick)
	_rings.multimesh.visible_instance_count = 0
	# They go wherever people do, and not just around the middle of the island.
	_rings.custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
	_rings.visibility_range_end = 0.0
	add_child(_rings)
	_visit = -1


## The season, the hour or the weather has changed.
func show_light(glitter: float) -> void:
	stream.recolor()
	flood.recolor()
	stream.shine(glitter)


## Once a frame. While the land still moves, the water waits: it would hang in the air.
func go(delta: float, model: ViewModel) -> void:
	if not _hills.moving.has_area():
		_draw(model)
	flood.pass_time(model.minutes_per_second() * delta, delta)


## Rings around everybody who wades through a stream, once a frame. `people` is where the feet are
## of those who can be seen, by villager id, and `sizes` how big they are next to an adult.
func wade(people: Dictionary, sizes: Dictionary) -> void:
	var places := ring_places(people, sizes)
	for i in places.size():
		_rings.multimesh.set_instance_transform(i, places[i])
	_rings.multimesh.visible_instance_count = places.size()


## Where the rings lie, and how big they are.
func ring_places(people: Dictionary, sizes: Dictionary) -> Array[Transform3D]:
	var places: Array[Transform3D] = []
	if _hills.streams == null or not stream.visible:
		return places
	for id: String in people:
		var feet: Vector3 = people[id]
		var level := _hills.stream_level(Vector2(feet.x, feet.z))
		if places.size() == MOST_WADE or is_nan(level) or level - feet.y < SHALLOW:
			continue
		var wide: float = (Water.RING + LEGS * 2.0) * sizes.get(id, 1.0)
		var at := Vector3(feet.x, level + Water.LIFTS, feet.z)
		places.append(Transform3D(Basis.from_scale(Vector3(wide, 1.0, wide)), at))
	return places


func _draw(model: ViewModel) -> void:
	var now := [_hills.version, _hills.settled, _hills.water_version]
	var is_first := _visit != model.visit
	if now == _drawn and not is_first:
		return
	_visit = model.visit
	_drawn = now
	stream.visible = _hills.streams != null
	var is_new := _hills.stream_cells.keys().any(func(cell: int) -> bool: return cell not in _cells)
	_cells = _hills.stream_cells.duplicate()
	if _hills.streams != null:
		stream.show_streams(_hills.streams, _hills.height_at)
		if is_new and not is_first and not model.is_fast():
			stream.run()
	flood.show_flood(_hills.flooded(), _hills.cell(), _hills.height_at, is_first)
