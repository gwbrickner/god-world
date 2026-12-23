extends Node3D
## Water inland (#541): the streams that he carves, and floods. The sim says which cells are wet,
## hills.gd digs the beds, and the look is the artist's (look/stream_water.gd, flood_water.gd).
## This says when they're drawn again, and when water comes, rises and falls.

const FloodWater := preload("res://client/look/flood_water.gd")
const Hills := preload("res://client/hills.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const StreamWater := preload("res://client/look/stream_water.gd")
const ViewModel := preload("res://client/view_model.gd")

var stream: StreamWater
var flood: FloodWater

var _hills: Hills
var _visit := -1  # the connection that it was drawn for
var _drawn := []  # what of the hills it was drawn for
var _cells := {}  # of the streams that are drawn


func _init(hills: Hills) -> void:
	_hills = hills


func use_library(library: ModelLibrary) -> void:
	for old: Node in [stream, flood]:
		if old != null:
			old.queue_free()
	var palette := library.materials().palette
	stream = StreamWater.new(palette, library.model_set())
	flood = FloodWater.new(palette, library.model_set())
	add_child(stream)
	add_child(flood)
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
