extends "people_case.gd"
## Who lies where in the wreck (#594).

const Blankets := preload("res://client/blankets.gd")

const WRECK := {"id": "wreck", "label": "The wreck", "x": -16.0, "z": 47.0, "radius": 4.0}
const HOMES := [{"place": "wreck", "beds": 8, "residents": ["ana", "tom"]}]


func before_each() -> void:
	super()
	_introduce({}, [WRECK.merged({"provides": []})])


## Both at the edge of the wreck, inside it.
func _in_the_wreck(doing: String, ana := {}) -> void:
	var at := {"x": -14.0, "z": 43.0, "place": "wreck", "inside": true, "doing": doing}
	_snapshot(at, at.merged(ana, true), {"houses": HOMES})


func _spots() -> Array[Transform3D]:
	return _view.place_shapes["wreck"].work_spots("sleep")


func _bed_of(id: String) -> int:
	for i in _spots().size():
		var spot := _spots()[i].origin
		if _flat(id).distance_to(Vector2(spot.x, spot.z)) < 0.02:
			return i
	return -1


func test_everybody_lies_on_a_blanket_of_their_own() -> void:
	_in_the_wreck("sleep", {"doing": "rest_ill"})
	_wait(3.0)
	assert_eq(_spots().size(), 8)
	assert_eq([_bed_of("ana"), _bed_of("tom")], [0, 1])
	assert_true(_view.bodies["tom"].visible)
	assert_eq(_person("tom").word(), "sleep")
	assert_eq(_person("ana").word(), "rest_ill", "whoever is ill lies there too")
	assert_almost_eq(_view.bodies["tom"].position.y, _spots()[1].origin.y, 0.02)


func test_they_go_there_and_get_up_without_a_jump() -> void:
	_snapshot({"x": -14.0, "z": 43.0}, {"x": 0.0, "z": 0.0}, {"houses": HOMES})
	_wait(0.5)
	_in_the_wreck("sleep")
	var last := _flat()
	var has_lain := false
	for i in 300:
		if i == 200:
			_snapshot({"x": -14.0, "z": 43.0}, {"x": 0.0, "z": 0.0}, {"houses": HOMES})
		_wait(1.0 / 30.0)
		assert_lt(_flat().distance_to(last), 0.25)
		if _person().word() == "sleep":
			has_lain = true
			assert_eq(_bed_of("tom"), 1, "only on the blanket")
		last = _flat()
	assert_true(has_lain)
	assert_almost_eq(last, Vector2(-14.0, 43.0), Vector2(0.05, 0.05))


func test_it_is_the_same_blanket_every_night() -> void:
	_in_the_wreck("sleep")
	_wait(3.0)
	_snapshot({"x": -14.0, "z": 40.0}, {"x": -12.0, "z": 40.0}, {"houses": HOMES})
	_wait(5.0)
	assert_eq(_bed_of("tom"), -1, "up and away")
	var only_tom := [HOMES[0].merged({"residents": ["tom"]}, true)]
	var at := {"x": -14.0, "z": 43.0, "place": "wreck", "inside": true, "doing": "sleep"}
	_snapshot(at, {"x": -12.0, "z": 40.0}, {"houses": only_tom})
	_wait(10.0)
	assert_eq(_bed_of("tom"), 1, "also when somebody has moved out")


func test_children_lie_next_to_a_parent() -> void:
	for one: Array in [["a", "x", "adult"], ["b", "x", "adult"], ["c", "x", "small_child"]]:
		_model.villagers[one[0]] = ViewModel.Villager.new()
		_model.villagers[one[0]].family = one[1]
		_model.villagers[one[0]].looks = {"body": one[2]}
	assert_eq(Blankets.in_order(["a", "b", "c"], _model), ["a", "c", "b"] as Array[String])


func test_in_a_house_nobody_is_seen() -> void:
	var at := {"x": -14.0, "z": 43.0, "place": "house", "inside": true, "doing": "sleep"}
	_snapshot(at, at)
	_wait(1.0)
	assert_false(_view.bodies["tom"].visible)
