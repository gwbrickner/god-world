extends "people_case.gd"
## Low tide in the app (#665): the sea goes out, and what floats and who combs the beach with it.

const Hills := preload("res://client/hills.gd")
const LowTide := preload("res://client/look/low_tide.gd")
const Workplaces := preload("res://client/workplaces.gd")

const LOW := {"tide": "low"}
const FAST := {"speed": {"mode": "fast", "until_tick": null, "until_text": null}}
const JETTY := Vector2(0.0, 52.0)
const BEACH := Vector2(-36.0, 44.0)

var _beach := {"id": "shell_beach", "label": "", "x": -36, "z": 44, "radius": 3, "provides": []}


func before_each() -> void:
	super()
	var jetty := {"id": "fishing_spot", "label": "", "x": 0, "z": 52, "radius": 2, "provides": []}
	_introduce({}, [jetty, _beach])
	_model.apply("ground", _shore(), 0)


## Flat land. The app lets it fall into the sea around its edge.
func _shore() -> Dictionary:
	var heights := range(3600).map(func(_i: int) -> int: return 0)
	return {"size": 60, "cell": 2.0, "heights": heights, "trodden": [], "water": []}


func _alive() -> Object:
	return _view._alive


func _sea() -> float:
	return _alive()._sea.position.y


func _depth_at(at: Vector2) -> float:
	return Hills.SEA_LEVEL - _alive().tide.drop() - _model.hills.height_at(at.x, at.y)


func test_the_sea_goes_out_slowly_with_everything_that_floats() -> void:
	_snapshot({})
	_wait(0.5)
	var usual := _sea()
	_snapshot({}, {}, LOW)
	_wait(1.0)
	assert_almost_eq(_sea(), usual, 0.02, "not at once")
	for i in 14:
		_snapshot({}, {}, LOW)
		_wait(5.0)
	assert_almost_eq(_sea(), usual - LowTide.DROP, 0.001)
	assert_true(_alive().tide.visible)
	assert_gt(_alive().tide._lying.size(), 0, "things lie there")
	assert_eq(_alive()._rings.size(), 1)
	for ring: Node3D in _alive()._rings:
		assert_almost_eq(ring.position.y, -LowTide.DROP, 0.001)
	for i in 14:
		_snapshot({})
		_wait(5.0)
	assert_almost_eq(_sea(), usual, 0.001)
	assert_false(_alive().tide.visible)


func test_at_once_in_fast_speed_and_for_whoever_comes_later() -> void:
	_snapshot({}, {}, LOW)
	_view._process(0.0)
	assert_eq(_alive().tide.drop(), LowTide.DROP, "it was low already")
	_snapshot({}, {}, FAST)
	_view._process(0.0)
	assert_eq(_alive().tide.drop(), 0.0)
	_snapshot({}, {}, FAST.merged(LOW))
	_view._process(0.0)
	assert_eq(_alive().tide.drop(), LowTide.DROP)


func test_the_jetty_keeps_its_water() -> void:
	_snapshot({}, {}, LOW)
	_view._process(0.0)
	assert_gt(_depth_at(JETTY + Vector2(0.0, 3.0)), 0.2)


func test_who_combs_the_beach_walks_on_the_wet_sand_and_never_in_the_water() -> void:
	var there := {"x": -34.5, "z": 41.5, "place": "shell_beach", "doing": "fish"}
	var other := there.merged({"x": -33.8}, true)
	for i in 8:
		_snapshot(there, other)
		_wait(5.0)
	assert_eq(_person().word(), "fish", "as always while the water is high")
	var farthest := 0.0
	var seen := {}
	for i in 60:
		_snapshot(there, other, LOW if i < 36 else {})
		for part in 10:
			_wait(0.5)
			for id: String in ["tom", "ana"]:
				var deep := _depth_at(_flat(id))
				if deep > 0.02:
					fail_test("%s stands %.2f m deep in minute %d" % [id, deep, i])
				var shape: Node3D = _view.place_shapes["shell_beach"]
				var at: Vector3 = shape.to_local(_view.bodies[id].position)
				farthest = maxf(farthest, shape.shore - at.z)
		if i == 30:
			assert_eq(_person().word(), Workplaces.COMBS)
			assert_gt(_flat("tom").distance_to(_flat("ana")), 0.5)
		seen[_person().word()] = true
	assert_gt(farthest, 0.6, "out where the sea was")
	assert_eq(_person().word(), "fish", "and back again")


func test_without_a_shore_nothing_happens() -> void:
	var flat := IslandView.new(ViewModel.new())
	add_child_autofree(flat)
	flat.set_process(false)
	flat._model.apply(
		"snapshot", {"time_text": "", "speed": SPEED, "villagers": [], "tide": "low"}, 1
	)
	flat._process(0.1)
	assert_eq(flat._alive.tide.drop(), 0.0)
