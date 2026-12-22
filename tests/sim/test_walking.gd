extends "people_case.gd"
## The ways people may go when the sim's are faster than legs (look/walking.json, #382).

const Trail := preload("res://client/trail.gd")

const TOP := 1.08  # an adult's fastest walk

var _x := 0.0


## Tom walks this far, a tick for each step, and a snapshot comes every 5 seconds as in the game.
func _walk(steps: int, metres: float, more := {}) -> void:
	for i in steps:
		_x += metres
		_snapshot({"x": _x, "doing": "walk"}, {}, more)
		_wait(5.0)


func _start(way: String, body := "adult") -> void:
	_x = -30.0
	_view._crowd.way = way
	_introduce({"tom": {"skin": 1, "hair": 1, "body": body}})
	_snapshot({"x": _x})
	_wait(5.0)
	# The artist's own is on its way. Until then a faster walk stands in for it.
	var data := _view._library.people().moves.data
	if "run" not in data:
		data["run"] = data["walk"].merged({"seconds": 0.4}, true)


func test_a_brisk_walk_falls_behind_and_catches_up() -> void:
	_start("A")
	_walk(2, 15.0)
	assert_eq(_person().word(), "walk")
	assert_almost_eq(_flat().x, -30.0 + 10.0 * TOP, 0.6, "no faster than legs")
	assert_eq(_person()._player.speed_scale, 2.0)
	var feet := _view.bodies["tom"].position
	assert_eq(_model.villager_on_line(feet + Vector3.UP * 9.0, Vector3.DOWN), "tom")
	for i in 5:
		_snapshot({"x": _x, "doing": "chop"})
		_wait(5.0)
	assert_almost_eq(_flat().x, _x, 0.01)
	assert_eq(_person().word(), "chop", "and only then they work")


func test_nobody_is_ever_more_than_six_minutes_behind() -> void:
	_start("A")
	var was := {}
	for i in 12:
		_x += 5.0 if i % 2 == 0 else 12.0
		_snapshot({"x": _x, "doing": "walk"})
		was[_tick] = _x
		_wait(5.0)
		if _tick - Trail.MOST_BEHIND in was:
			assert_gte(_flat().x, was[_tick - Trail.MOST_BEHIND] - 0.01)


func test_children_and_people_in_the_rain_run_the_second_way() -> void:
	var rain := {"weather": {"kind": "rain", "temperature": 9}}
	for case: Array in [
		["B", "adult", {}, "walk"],
		["B", "adult", rain, "run"],
		["B", "child", {}, "run"],
		["B", "elder", rain, "walk"],
		["A", "child", rain, "walk"],
	]:
		before_each()
		_start(case[0], case[1])
		_walk(1, 15.0, case[2])
		assert_eq(_person().word(), case[3], str(case))


func test_the_third_way_is_always_where_the_sim_is() -> void:
	_start("C")
	_walk(3, 15.0)
	assert_almost_eq(_flat().x, _x, 0.01)


func test_in_fast_time_nobody_falls_behind() -> void:
	_start("A")
	var fast := {"speed": {"mode": "fast", "until_tick": null, "until_text": null}}
	for i in 4:
		_x += 15.0
		_snapshot({"x": _x, "doing": "walk"}, {}, fast)
		_wait(0.8)
	assert_almost_eq(_flat().x, _x, 0.01)
	assert_eq(_person().word(), "walk")


func test_a_slow_walk_is_not_hurried() -> void:
	_start("A")
	_walk(1, 2.0)
	assert_lt(_person()._player.speed_scale, 1.0)
	assert_almost_eq(_flat().x, _x, 0.01, "there with the sim")


func test_they_are_seen_until_they_are_inside() -> void:
	_start("A")
	_x += 15.0
	_snapshot({"x": _x, "doing": "sleep", "inside": true})
	_wait(5.0)
	assert_true(_person().visible, "still on the way home")
	assert_eq(_person().word(), "walk")
	_wait(10.0)
	assert_false(_person().visible)


func test_they_carry_it_as_long_as_they_are_on_the_way() -> void:
	_start("A")
	_snapshot({"x": _x, "carrying": "wood", "doing": "carry"})
	_wait(1.0)
	_x += 8.0
	_snapshot({"x": _x, "doing": "chop"})  # the sim has put it down already
	_wait(3.0)
	assert_eq([_person().word(), _person().item()], ["carry", "wood"])
	_wait(12.0)
	assert_eq([_person().word(), _person().item()], ["chop", ""])


func test_a_gap_puts_them_where_the_sim_is() -> void:
	_start("A")
	_tick += 100
	_snapshot({"x": 25.0})
	_wait(0.1)
	assert_eq(_flat().x, 25.0)


func test_the_corners_of_a_way_are_kept() -> void:
	var trail := Trail.new()
	trail.put(Vector2.ZERO)
	trail.add(Vector2(3, 0), 1, "")
	trail.add(Vector2(3, 0), 2, "")
	trail.add(Vector2(3, 4), 3, "wood")
	assert_eq(trail.length(), 7.0)
	trail.go(1.0, 5.0, 0.0, 3, 5.0)
	assert_almost_eq(trail.at, Vector2(3, 2), Vector2(0.001, 0.001))
	assert_eq(trail.carrying(), "wood")
	trail.go(1.0, 5.0, 0.0, 3, 5.0)
	assert_true(trail.is_there())


func test_rounding_keeps_nobody_on_the_way() -> void:
	for i in 200:
		var trail := Trail.new()
		trail.put(Vector2(i * 0.37, -i * 0.11))
		trail.add(Vector2(-i * 0.73, 7.3 + i * 0.19), 1, "")
		var left := 3.0
		for frame in 11:
			trail.go(0.35, INF, left, 1, 3.0)
			left = maxf(left - 0.35, 0.0)
		assert_true(trail.is_there(), "way %d" % i)
