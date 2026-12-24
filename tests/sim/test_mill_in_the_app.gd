extends "people_case.gd"
## Who pushes the hand mill, and the stone that turns (#708).

const HandMill := preload("res://client/hand_mill.gd")
const PlacedModel := preload("res://client/placed_model.gd")

const MILL := {"id": "mill", "building": "hand_mill", "label": "", "x": 0.0, "z": -20.0}
const LOOKS := {"tom": {"body": "adult"}, "ana": {"body": "adult"}}
const FAST := {"speed": {"mode": "fast", "until_tick": null, "until_text": null}}
const AT_IT := {"x": 0.0, "z": -17.2, "place": "mill", "doing": ""}


func before_each() -> void:
	super()
	var more := {"radius": 2.1, "provides": [], "w": 3, "d": 3, "look": 0}
	_introduce(LOOKS, [MILL.merged(more)])


func _mill() -> PlacedModel:
	return _view.place_shapes["mill"]


func _turned() -> float:
	return _mill().find_children("stone_lod0", "Node3D", true, false)[0].rotation.y


## For so many minutes. `each` is called for every step.
func _go_on(tom: Dictionary, ana: Dictionary, minutes: int, each := Callable()) -> void:
	for i in minutes:
		_snapshot(tom, ana)
		for k in 150:
			_wait(1.0 / 30.0)
			if each.is_valid():
				each.call()


func test_whoever_is_there_walks_round_with_the_stone() -> void:
	_go_on(AT_IT, {"x": 20.0}, 3)
	assert_eq(_person().word(), HandMill.GRIND)
	assert_ne(_person("ana").word(), HandMill.GRIND)
	var last := [_flat(), _turned()]
	var way := [0.0, 0.0]
	_go_on(
		AT_IT,
		{"x": 20.0},
		2,
		func() -> void:
			var at := _flat()
			var out := at - Vector2(0.0, -20.0)
			assert_almost_eq(out.length(), 0.854, 0.02, "always at the arm")
			way[0] += at.distance_to(last[0])
			var turn := angle_difference(last[1], _turned())
			assert_between(turn, 0.0, 0.1, "one way round, and no jump")
			way[1] += turn
			last[0] = at
			last[1] = _turned()
	)
	assert_gt(way[0], 2.0, "they get round")
	assert_almost_eq(way[0], way[1] * 0.854, 0.1, "just as fast as the stone")
	var pace: float = _view._crowd.pace_of("tom", HandMill.GRIND)
	assert_almost_eq(way[0] / 10.0, pace, pace * 0.1, "so that no foot slides")


func test_two_push_on_both_sides_and_the_stone_waits_for_the_second() -> void:
	_go_on(AT_IT, {"x": 9.0, "z": -12.0}, 2)
	_snapshot(AT_IT, AT_IT.merged({"x": 2.4, "z": -18.5}, true))
	_wait(0.3)
	var before := _turned()
	_wait(0.3)
	assert_almost_eq(_turned(), before, 0.001, "she's still on her way")
	_go_on(AT_IT, AT_IT.merged({"x": 2.4, "z": -18.5}, true), 3)
	assert_ne(_turned(), before)
	assert_eq(_person("ana").word(), HandMill.GRIND)
	assert_almost_eq(_flat("tom").distance_to(_flat("ana")), 1.71, 0.05, "across from each other")


func test_nobody_there_and_it_stands_still() -> void:
	_go_on(AT_IT, {"x": 20.0}, 2)
	_go_on({"x": 0.0, "z": -5.0}, {"x": 20.0}, 1)
	var before := _turned()
	_go_on({"x": 0.0, "z": -5.0}, {"x": 20.0}, 1)
	assert_eq(_turned(), before)
	assert_ne(_person().word(), HandMill.GRIND)
	var busy := [{"doing": "talk"}, {"carrying": "food"}, {"doing": "sleep"}, {"cart": true}]
	for tom: Dictionary in busy:
		_go_on(AT_IT.merged(tom, true), {"x": 20.0}, 1)
		assert_eq(_view._mill._pushes.size(), 0, str(tom))


func test_in_fast_speed_nobody_pushes() -> void:
	_go_on(AT_IT, {"x": 20.0}, 1)
	_snapshot(AT_IT, {"x": 20.0}, FAST)
	_wait(0.2)
	assert_eq(_view._mill._pushes.size(), 0)


func test_the_stone_comes_with_the_finished_mill() -> void:
	var site := {"id": "site", "building": "hand_mill", "label": "hand mill", "x": 20.0, "z": 0.0}
	site.merge({"w": 3, "d": 3, "look": 0, "stage": 2, "stage_label": "roof", "progress": 0.9})
	site.merge({"missing": {}, "builders": []})
	_snapshot({}, {}, {"projects": [site]})
	_wait(0.1)
	assert_true(_mill().is_showing("stone"))
	var shape: PlacedModel = _view.project_shapes["site"]
	assert_false(shape.is_showing("stone"), "not before the roof is on")
	assert_true(shape.is_showing("roof"))
