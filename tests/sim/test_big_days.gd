extends "people_case.gd"
## The village's big days in the app (#470).

const Hills := preload("res://client/hills.gd")
const LanternBoats := preload("res://client/look/lantern_boats.gd")

const SHORE := Vector2(0.0, 56.0)
const WELL := {"id": "well", "label": "The well", "x": 0.0, "z": 0.0, "radius": 2.0}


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
	assert_eq(_boats()._boats.size(), 2)
	_wait(1.0)
	var there := _boats().place_of(0, 60.0)
	assert_gt(there.z, SHORE.y + 20.0, "out on the sea")
	_evening(61)
	assert_gt(_boats().place_of(0, 61.0).z, there.z)
	var before := _boats()
	_evening(62)
	assert_eq(_boats(), before, "not laid out again")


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
	assert_eq(_view._crowd._big_day.size(), 0)


func test_without_a_shore_there_are_no_boats() -> void:
	_model.hills.clear()
	_evening(5)
	assert_null(_boats())


## The hour before a wedding, or during it, with Tom and Ana under the arch or as guests.
func _wedding(couple: Array, more := {}) -> void:
	var at := {"x": 0.0, "z": 2.5, "doing": "celebrate", "place": "well"}
	var wedding := {"place": "well", "villager_ids": couple, "start_tick": 60, "until_tick": 180}
	_snapshot(at, at.merged({"x": 1.0}, true), {"wedding": wedding}.merged(more, true))
	_view._process(0.05)


func test_a_wedding_has_an_arch_with_the_couple_under_it() -> void:
	_introduce({}, [WELL.merged({"provides": []})])
	_wedding(["tom", "ana"])
	_wait(6.0)
	var feast: Node3D = _view._big_days._feast
	assert_not_null(feast)
	assert_almost_eq(_flat("tom").distance_to(_flat("ana")), 0.54, 0.05, "side by side")
	assert_between(_flat("tom").length(), 2.5, 4.5)
	assert_eq(_person().word(), "stand")
	assert_true(feast._strings.all(func(one: Node3D) -> bool: return one.visible))
	assert_almost_eq(feast._things[0].scale, Vector3.ONE, Vector3.ONE * 0.01)


func test_guests_sit_on_the_benches() -> void:
	_introduce({}, [WELL.merged({"provides": []})])
	_wedding(["old", "older"])
	_wait(8.0)
	for id: String in ["tom", "ana"]:
		assert_eq(_person(id).word(), "sit", id)
		var up: float = (
			_view.bodies[id].position.y - _model.hills.height_at(_flat(id).x, _flat(id).y)
		)
		assert_almost_eq(up, 0.42, 0.1, "on the bench")
	assert_gt(_flat("tom").distance_to(_flat("ana")), 0.5)


func test_nothing_comes_out_where_there_is_no_room() -> void:
	var house := {"label": "", "z": 0.0, "radius": 5.0, "provides": [], "building": "house"}
	var houses := [WELL.merged({"provides": []})]
	for i in 8:
		var way := Vector2.from_angle(TAU * i / 8.0) * 7.0
		var one := house.merged({"id": "h%d" % i, "x": way.x, "z": way.y, "w": 6, "d": 5}, true)
		houses.append(one)
	_introduce({}, houses)
	_snapshot({})
	_view._process(0.05)
	_wedding(["tom", "ana"])
	assert_null(_view._big_days._feast)


func test_after_the_wedding_everything_goes_away() -> void:
	_introduce({}, [WELL.merged({"provides": []})])
	_wedding(["tom", "ana"])
	_wait(5.0)
	var feast: Node3D = _view._big_days._feast
	_snapshot({"x": 0.0, "z": 2.5}, {"x": 1.0, "z": 2.5})
	_view._process(0.05)
	assert_null(_view._big_days._feast)
	assert_false(feast.is_queued_for_deletion(), "softly")
	assert_false(feast._strings[0].visible)
	assert_eq(_view._crowd._big_day.size(), 0)


func test_flowers_and_candles_at_a_funeral() -> void:
	var grave := {"id": "old", "name": "Old", "family": "a", "x": 20.0, "z": 5.0}
	_model.graves = [grave]
	_snapshot({}, {}, {"funeral": {"villager_id": "old", "until_tick": 99}})
	_view._process(0.05)
	var feast: Node3D = _view._big_days._feast
	assert_not_null(feast)
	for thing: Node3D in feast._things:
		var at := thing.global_position
		assert_lt(Vector2(at.x, at.z).distance_to(Vector2(20.0, 5.0)), 1.5)
	assert_eq(feast.places([], []), {})
