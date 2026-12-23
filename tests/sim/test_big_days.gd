extends "people_case.gd"
## The village's big days in the app (#470).

const Feast := preload("res://client/feast.gd")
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
	_wait(9.0)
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
	_wait(16.0)
	for id: String in ["tom", "ana"]:
		assert_eq(_person(id).word(), "sit", id)
		var up: float = (
			_view.bodies[id].position.y - _model.hills.height_at(_flat(id).x, _flat(id).y)
		)
		assert_almost_eq(up, 0.42, 0.1, "on the bench")
	assert_gt(_flat("tom").distance_to(_flat("ana")), 0.5)


## Whether nothing's built there: free ground up to a wall all around the well.
func _within(metres: float) -> Callable:
	return func(spot: Vector2) -> bool: return spot.length() < metres


func test_a_wide_square_has_the_big_wedding_and_a_narrow_one_the_small() -> void:
	assert_eq(Feast.wedding_for(Vector2.ZERO, _within(20.0))[0], "wedding")
	assert_eq(Feast.wedding_for(Vector2.ZERO, _within(7.0))[0], "small_wedding")
	assert_eq(Feast.wedding_for(Vector2.ZERO, _within(4.0)), [])
	# Only on one side there's room for the big one, and it's found.
	var strip := func(spot: Vector2) -> bool: return spot.x > 0.0 and absf(spot.y) < 5.6
	var found := Feast.wedding_for(Vector2.ZERO, strip)
	assert_eq(found[0], "wedding")
	assert_almost_eq(found[1], 90.0, 0.1)


func test_every_guest_has_a_place_of_their_own_on_free_ground() -> void:
	_introduce({}, [WELL.merged({"provides": []})])
	_snapshot({})
	_wait(0.1)
	var guests := range(40).map(func(i: int) -> String: return "g%d" % i)
	var library: Object = _view._library
	for which: String in ["wedding", "small_wedding"]:
		var feast := Feast.new(which, library, Vector3.ZERO, _model.hills.height_at, 90.0, true)
		add_child_autofree(feast)
		var places := feast.places(["tom", "ana"], guests)
		assert_eq(places.size(), 2 + (23 if which == "wedding" else 6), which)
		var spots := places.values().map(func(stand: Object) -> Vector2: return stand.at)
		var room := Feast.room_of(which).grow(0.01)
		for i in spots.size():
			# As it was before the feast was turned: from x back to z.
			assert_true(room.has_point(spots[i].rotated(PI / 2.0)), "%s %s" % [which, spots[i]])
			for k in i:
				assert_gt(spots[i].distance_to(spots[k]), 0.5, "no spot is given twice")
		var couple: Vector2 = (places["tom"].at + places["ana"].at) / 2.0
		for id: String in guests.filter(func(id: String) -> bool: return id in places):
			if places[id].doing != "sit":
				var way: Vector2 = couple - places[id].at
				var off := angle_difference(places[id].facing, atan2(way.x, way.y))
				assert_lt(absf(off), 0.1, "they look at the couple")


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


func test_it_comes_up_softly_for_whoever_is_there_already() -> void:
	_introduce({}, [WELL.merged({"provides": []})])
	_snapshot({})
	_wait(0.2)
	_wedding(["tom", "ana"])
	var feast: Node3D = _view._big_days._feast
	assert_lt(feast._things[0].scale.x, 0.5)
	assert_false(feast._strings[0].visible)
	for i in 20:
		feast._tween.custom_step(0.5)
	assert_almost_eq(feast._things[0].scale, Vector3.ONE, Vector3.ONE * 0.01)
	assert_true(feast._strings[0].visible, "garlands hang on what stands")


func test_nobody_brings_a_basket_to_a_funeral() -> void:
	var with_food := {"doing": "carry", "carrying": "food", "trade": "fisher"}
	_snapshot(with_food)
	_wait(0.5)
	assert_eq(_person().item(), "food")
	var funeral := {"funeral": {"villager_id": "old", "until_tick": 99}}
	_snapshot(with_food.merged({"x": 9.0}, true), {}, funeral)
	_wait(0.5)
	assert_eq(_person().item(), "")
	assert_ne(_person().word(), "carry")
	assert_true(_person().has_empty_hands)
	_snapshot(with_food.merged({"doing": "chop"}, true), {}, funeral)
	_wait(0.5)
	assert_false(_person().has_empty_hands, "whoever works meanwhile needs their tools")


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
	grave.merge({"cause": "old_age", "age": 70})
	_model.graves = [grave]
	_snapshot({}, {}, {"funeral": {"villager_id": "old", "until_tick": 99}})
	_view._process(0.05)
	var feast: Node3D = _view._big_days._feast
	assert_not_null(feast)
	for thing: Node3D in feast._things:
		var at := thing.global_position
		assert_lt(Vector2(at.x, at.z).distance_to(Vector2(20.0, 5.0)), 1.5)
	assert_eq(feast.places([], []), {})


func test_the_stone_stands_once_the_funeral_is_over() -> void:
	var grave := {"id": "old", "name": "Old", "family": "a", "x": 20.0, "z": 5.0}
	grave.merge({"cause": "old_age", "age": 70})
	var other := grave.merged({"id": "older", "x": 24.0}, true)
	var funeral := {"funeral": {"villager_id": "old", "until_tick": 99}}
	var tom := {"x": 22.6, "z": 5.0, "doing": "mourn"}  # nearer to the other grave
	_model.graves = [other]
	_snapshot(tom, {}, funeral)
	_view._process(0.05)
	assert_null(_view._big_days._feast, "nobody knows yet where")
	_model.graves = [other, grave]
	_snapshot(tom, {}, funeral)
	_wait(4.0)
	assert_eq(_view.grave_shapes.keys(), ["older"], "no stone and no mound yet")
	assert_not_null(_view._big_days._feast, "but flowers and candles")
	assert_almost_eq(_flat(), Vector2(22.6, 5.0), Vector2(0.02, 0.02), "where the sim put them")
	assert_true(_looks_at("tom", Vector2(20.0, 5.0)), "and they turn to it")
	assert_true(_view._big_days.covers(Vector2(20.0, 8.0)), "nothing else stands there")
	assert_false(_view._big_days.covers(Vector2(20.0, 8.5)))
	_snapshot(tom)
	_view._process(0.05)
	assert_eq(_view.grave_shapes.size(), 2)
	assert_null(_view._big_days._feast)


func test_the_couple_wears_wreaths_on_their_day() -> void:
	_introduce()
	_snapshot({}, {"x": 9.0})
	_view._process(0.05)
	assert_null(_person()._wreath)
	var wedding := {"place": "well", "villager_ids": ["tom", "ana"], "start_tick": 5}
	_snapshot({}, {"x": 9.0}, {"wedding": wedding})
	_view._process(0.05)
	assert_not_null(_person()._wreath)
	_snapshot({}, {"x": 9.0})
	_view._process(0.05)
	assert_null(_person()._wreath)


func test_no_hood_over_a_wreath() -> void:
	_introduce()
	var wedding := {"place": "well", "villager_ids": ["tom", "ana"], "start_tick": 5}
	var storm := {"weather": {"kind": "rain"}, "time_text": "autumn day 5, year 1, 12:00"}
	_snapshot({}, {"x": 9.0}, storm)
	_view._process(0.05)
	assert_eq(_person()._dressed["hat"], "hood", "it's cold and wet")
	_snapshot({}, {"x": 9.0}, storm.merged({"wedding": wedding}))
	_view._process(0.05)
	assert_eq(_person()._dressed["hat"], "")
	assert_not_null(_person()._wreath)
