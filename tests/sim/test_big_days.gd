extends "people_case.gd"
## The village's big days in the app (#470).

const Hills := preload("res://client/hills.gd")
const LanternBoats := preload("res://client/look/lantern_boats.gd")

const SHORE := Vector2(0.0, 56.0)


func before_each() -> void:
	super()
	_introduce()
	var heights := range(3600).map(func(_i: int) -> int: return 40)
	var ground := {"size": 60, "cell": 2.0, "heights": heights, "trodden": [], "water": []}
	_model.apply("ground", ground, 0)


## Both at the shore, so many minutes after the first boat.
func _evening(minutes: int, is_on := true) -> void:
	_tick = 1000 + minutes - 1
	var at := {"x": 0.0, "z": 56.0, "doing": "watch_boats"}
	var more := {}
	if is_on:
		var boats := {"villager_id": "old", "since_tick": 1000, "by": ["ana", "tom"]}
		more = {"lantern_boats": boats.merged({"x": SHORE.x, "z": SHORE.y})}
	_snapshot(at, at, more)
	_view._process(0.05)


func _boats() -> LanternBoats:
	return _view._big_days._boats


func test_everybody_kneels_at_the_water_with_a_place_of_their_own() -> void:
	_evening(1)
	_wait(6.0)
	assert_gt(_flat("tom").distance_to(_flat("ana")), 0.5)
	for id: String in ["tom", "ana"]:
		var at := _flat(id)
		var ahead := at + at.normalized() * 1.5
		assert_lt(_model.hills.height_at(ahead.x, ahead.y), Hills.SEA_LEVEL, "at the edge")
		assert_true(_looks_at(id, at + Vector2(0.0, 5.0)), "out to the sea")
		assert_eq(_person(id).word(), "watch_boats")


func test_the_boats_come_from_the_minutes_alone() -> void:
	_evening(60)
	_view._process(0.05)  # the boats come once people are drawn, for their colours
	assert_eq(_boats()._boats.size(), 2)
	_wait(1.0)
	var there := _boats().place_of(0, 60.0)
	assert_gt(there.z, SHORE.y + 20.0, "out on the sea")
	_evening(61)
	assert_gt(_boats().place_of(0, 61.0).z, there.z)
	var before := _boats()
	_evening(62)
	assert_eq(_boats(), before, "not laid out again")


func test_they_kneel_at_their_places_before_the_first_boat() -> void:
	_evening(-20)
	_wait(6.0)
	var before := [_flat("tom"), _flat("ana")]
	assert_gt(before[0].distance_to(before[1]), 0.5)
	assert_true(_boats()._boats.all(func(boat: Node3D) -> bool: return not boat.visible))
	_evening(0)
	_wait(3.0)
	assert_eq([_flat("tom"), _flat("ana")], before, "nobody gets up again")
	_evening(1)
	_wait(12.0)
	assert_true(_boats()._boats[0].visible, "a minute later it's on the water")
	assert_eq([_flat("tom"), _flat("ana")], before)


func test_they_never_jump_between_two_snapshots() -> void:
	_evening(30)
	_wait(2.0)
	_evening(31)
	var last := _boats().minutes
	for i in 60:
		_wait(1.0 / 30.0)
		assert_between(_boats().minutes - last, -0.001, 0.5)
		last = _boats().minutes
	assert_almost_eq(last, 31.0, 0.6)


func test_nothing_is_left_when_it_is_over() -> void:
	_evening(5)
	_evening(6, false)
	assert_null(_boats())
	assert_eq(_view._crowd._shore.size(), 0)


func test_without_a_shore_there_are_no_boats() -> void:
	_model.hills.clear()
	_evening(5)
	assert_null(_boats())
