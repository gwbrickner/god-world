extends GutTest
## Streams and floods as the app shows them (#541).

const IslandView := preload("res://client/island_view.gd")
const ViewModel := preload("res://client/view_model.gd")

const SPEED := {"mode": "normal", "until_tick": null}
const NOON := "summer day 5, year 1, 12:00"
const SIZE := 60

var _model: ViewModel
var _view: IslandView


func before_each() -> void:
	_model = ViewModel.new()
	_view = add_child_autofree(IslandView.new(_model))
	_view.set_process(false)
	_view._daylight.set_process(false)
	_connect_to({})


## Everything as it comes on connecting, with more in the ground.
func _connect_to(more: Dictionary) -> void:
	_model.apply("welcome", {"world_id": "inland", "time_text": NOON, "speed": SPEED}, 0)
	_model.apply("world_static", {"island_radius": 60.0, "places": [], "villagers": []}, 0)
	_model.apply("ground", _ground().merged(more, true), 0)
	var body := {"time_text": NOON, "speed": SPEED, "villagers": []}
	_model.apply("snapshot", body, _model.tick + 1)
	_view._daylight.skip()
	_view._process(0.1)


## Land that rises along x.
func _ground() -> Dictionary:
	var heights := range(SIZE * SIZE).map(func(i: int) -> int: return 30 + (i % SIZE) * 5)
	return {"size": SIZE, "cell": 2.0, "heights": heights, "trodden": [], "water": []}


func _stream() -> Array:
	return range(8).map(func(i: int) -> int: return 30 * SIZE + 26 + i)


func _change(cells: Array, is_wet: bool, streams := []) -> void:
	var changed := cells.map(func(i: int) -> Array: return [i, _ground()["heights"][i], 0, is_wet])
	_model.hills.apply({"changed": changed, "streams": streams}, 60.0, 1.0)


func test_a_stream_that_was_there_is_just_there() -> void:
	_connect_to({"water": _stream(), "streams": _stream()})
	var inland: Node3D = _view._alive.inland
	assert_true(inland.stream.visible)
	assert_not_null(inland.stream._strip.mesh)
	assert_eq(inland.stream._runs, inland.stream.EVERYWHERE)
	assert_eq(inland.flood.risen(), 0.0, "a stream is no flood")


func test_a_new_one_comes_down_its_bed_once_that_is_dug() -> void:
	var inland: Node3D = _view._alive.inland
	assert_false(inland.stream.visible)
	_change(_stream(), true, _stream())
	_view._process(0.5)
	assert_false(inland.stream.visible, "the land still moves")
	_view._process(0.6)
	assert_true(inland.stream.visible)
	assert_lt(inland.stream._runs, 100.0, "from the spring down")
	_change(_stream(), false)
	_view._process(1.1)
	assert_false(inland.stream.visible, "filled in again")


func test_nothing_grows_in_a_stream() -> void:
	_connect_to({"water": _stream(), "streams": _stream()})
	_view._plants.finish()
	_view._process(0.1)
	var line: PackedVector3Array = _model.hills.streams.lines[0].points
	for point in line:
		assert_false(_view._plants.is_free(Vector2(point.x, point.z)))
	assert_true(_view._plants.is_free(Vector2(0.0, 20.0)))


func test_no_prints_and_no_birds_in_the_water() -> void:
	_connect_to({"water": _stream(), "streams": _stream()})
	var line: PackedVector3Array = _model.hills.streams.lines[0].points
	var at := line[line.size() / 2]
	at.y = _model.hills.height_at(at.x, at.z)
	assert_eq(_view._alive._softness(at, true, 0.0, _model), 0.0)
	assert_eq(_view._alive._softness(Vector3(0.0, 0.0, 20.0), true, 0.0, _model), 1.0)
	assert_false(_view._alive._is_open(Vector2(at.x, at.z)))


func test_a_flood_rises_and_falls() -> void:
	var inland: Node3D = _view._alive.inland
	var low := [31 * SIZE + 30, 31 * SIZE + 31, 32 * SIZE + 30, 32 * SIZE + 31]
	_change(low, true)
	_view._process(0.1)
	assert_not_null(inland.flood._sheet.mesh)
	assert_lt(inland.flood.risen(), 0.1, "slowly")
	inland.flood.pass_time(1000.0, 60.0)
	assert_eq(inland.flood.risen(), 1.0)
	_change(low, false)
	_view._process(0.1)
	assert_gt(inland.flood.risen(), 0.9, "it falls as slowly")
	inland.flood.pass_time(1000.0, 60.0)
	assert_eq(inland.flood.risen(), 0.0)


func test_who_comes_during_a_flood_finds_it_there() -> void:
	_connect_to({"water": [31 * SIZE + 30, 31 * SIZE + 31]})
	assert_eq(_view._alive.inland.flood.risen(), 1.0)


func test_rings_around_whoever_wades_through_a_stream() -> void:
	_connect_to({"water": _stream(), "streams": _stream()})
	var inland: Node3D = _view._alive.inland
	var line: PackedVector3Array = _model.hills.streams.lines[0].points
	var middle := line[line.size() / 2]
	var feet := _model.on_ground(Vector2(middle.x, middle.z))
	var people := {"tom": feet, "ana": _model.on_ground(Vector2(0.0, 20.0))}
	inland.wade(people, {"tom": 0.6})
	var rings: MultiMesh = inland._rings.multimesh
	assert_eq(rings.visible_instance_count, 1, "only in the water")
	# Without a screen a MultiMesh forgets its transforms, so they're asked for before.
	var ring: Transform3D = inland.ring_places(people, {"tom": 0.6})[0]
	assert_almost_eq(ring.origin.y, middle.y, 0.05, "on the water, not on the ground")
	assert_gt(ring.origin.y, feet.y + 0.1)
	var small := ring.basis.get_scale().x
	var grown: Transform3D = inland.ring_places({"tom": feet}, {})[0]
	assert_gt(grown.basis.get_scale().x, small, "a child's are smaller")
	inland.wade({}, {})
	assert_eq(rings.visible_instance_count, 0)


func test_there_are_never_too_many_rings() -> void:
	_connect_to({"water": _stream(), "streams": _stream()})
	var inland: Node3D = _view._alive.inland
	var line: PackedVector3Array = _model.hills.streams.lines[0].points
	var feet := _model.on_ground(Vector2(line[8].x, line[8].z))
	var people := {}
	for i in 40:
		people["p%d" % i] = feet
	inland.wade(people, {})
	assert_eq(inland._rings.multimesh.visible_instance_count, inland.MOST_WADE)
