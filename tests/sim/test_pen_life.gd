extends "people_case.gd"
## Sheep and hens in the app (#630).

const Beast := preload("res://client/beast.gd")
const Creatures := preload("res://client/creatures.gd")
const PenLife := preload("res://client/pen_life.gd")

const NOON := "summer day 5, year 1, 12:00"
const FRAME := 1.0 / 20.0

var _creatures: Creatures


func before_each() -> void:
	super()
	_creatures = _view._creatures
	var pen := {"id": "pen_1", "label": "", "x": 0.0, "z": -20.0, "radius": 4.0, "provides": []}
	pen.merge({"building": "pen", "w": 6, "d": 5})
	var field := pen.merged({"id": "field_1", "building": "field", "x": 0.0, "z": 22.0}, true)
	field.merge({"w": 8, "d": 6, "radius": 5.0}, true)
	var house := pen.merged({"id": "house_1", "building": "house", "x": 0.0, "z": 2.0}, true)
	_introduce({}, [pen, field, house])


## One snapshot with so many animals at the pen. Everything of the view is there after it.
func _animals(sheep: int, hens: int, more := {}, loose := []) -> void:
	var pen := {"place": "pen_1", "sheep": sheep, "chicken": hens, "fence": 1.0}
	if not loose.is_empty():
		pen["loose"] = {"field": "field_1", "sheep": loose[0], "chicken": loose[1]}
	_snapshot({}, {}, {"pens": [pen], "time_text": NOON}.merged(more, true))
	_view._process(0.0)


func _count(kind: String) -> int:
	return (
		_creatures
		. beasts
		. values()
		. filter(func(beast: Beast) -> bool: return beast.kind == kind)
		. size()
	)


func _go(seconds: float) -> void:
	for i in ceili(seconds / FRAME):
		_creatures.go(FRAME, _model, _view._camera, _view.place_shapes)


func _in_pen(beast: Beast) -> Vector2:
	return Creatures._in_pen(beast.at, _view.place_shapes["pen_1"])


func test_as_many_as_there_are_and_never_more_than_fit() -> void:
	_animals(3, 5)
	assert_eq([_count("sheep"), _count("chicken")], [3, 5])
	_animals(2, 6)
	assert_eq([_count("sheep"), _count("chicken")], [2, 6])
	_animals(40, 30)
	assert_eq([_count("sheep"), _count("chicken")], [PenLife.MOST, PenLife.MOST])
	_animals(0, 0)
	assert_eq(_creatures.beasts.size(), 0)


func test_an_older_sim_and_a_village_without_a_pen_have_none() -> void:
	_snapshot({})
	_view._process(0.0)
	assert_eq(_creatures.beasts.size(), 0)


func test_everybody_has_a_spot_of_their_own_inside_the_fence() -> void:
	for tick in range(0, 2000, 13):
		for is_stormy: bool in [false, true]:
			var all := PenLife.arrange("pen_1", 12, 12, tick, is_stormy)
			assert_eq(all.size(), 24)
			for i in all.size():
				var at: Vector2 = all[i][1]
				if not PenLife.INSIDE.has_point(at) or PenLife.TROUGH.has_point(at):
					fail_test("%s stands at %s" % [all[i][0], at])
				if not is_stormy and PenLife.SHELTER.has_point(at):
					fail_test("%s stands in the shelter's wall" % all[i][0])
				for k in i:
					if all[k][1].distance_to(at) < 0.1:
						fail_test("two at %s, at tick %d" % [at, tick])
	assert_eq(PenLife.arrange("p", 5, 5, 77, false), PenLife.arrange("p", 5, 5, 77, false))


func test_twelve_sheep_have_room_without_standing_in_each_other() -> void:
	for tick in range(0, 2000, 13):
		var sheep := PenLife.arrange("pen_1", 12, 0, tick, false)
		assert_eq(sheep.size(), 12)
		for i in sheep.size():
			for k in i:
				if sheep[k][1].distance_to(sheep[i][1]) < 0.99:
					fail_test("too close at tick %d" % tick)


func test_they_never_walk_through_what_stands_in_the_pen() -> void:
	for kind: String in [PenLife.SHEEP, PenLife.CHICKEN]:
		for from in PenLife.spots(kind):
			for to in PenLife.spots(kind):
				var last := from
				for step in PenLife.way(from, to):
					assert_true(PenLife.is_clear(last, step), "%s to %s" % [last, step])
					last = step


func test_nobody_jumps_when_a_snapshot_comes() -> void:
	_animals(6, 6)
	var before := {}
	var moved := 0
	for minute in 60:
		_animals(6, 6)
		for i in 40:
			for id in _creatures.beasts:
				before[id] = _creatures.beasts[id].at
			_go(FRAME)
			for id in _creatures.beasts:
				var far: float = _creatures.beasts[id].at.distance_to(before[id])
				moved += int(far > 0.0)
				if far > 0.6 * FRAME:
					fail_test("%s went %.2f m in a frame" % [id, far])
	assert_gt(moved, 100, "they do walk about")


func test_they_sleep_at_night_and_go_under_the_roof_in_a_storm() -> void:
	_animals(2, 2, {"time_text": "summer day 5, year 1, 23:00"})
	_go(0.2)
	for beast: Beast in _creatures.beasts.values():
		assert_eq(beast.word(), "sleep")
	_animals(2, 2, {"weather": {"kind": "storm"}})
	_go(30.0)
	for beast: Beast in _creatures.beasts.values():
		assert_true(PenLife.SHELTER.grow(0.1).has_point(_in_pen(beast)), beast.kind)


func test_who_gets_out_runs_to_the_field_around_the_house_and_comes_home() -> void:
	_animals(3, 0)
	var bodies := _creatures.beasts.values()
	_animals(1, 0, {}, [2, 0])
	var house := Vector2(0.0, 2.0)
	for i in 60 * 20:
		_go(FRAME)
		for beast: Beast in _creatures.beasts.values():
			if beast.at.distance_to(house) < 3.9:
				fail_test("through the house, at %s" % beast.at)
	assert_eq(_creatures.beasts.size(), 3)
	for beast: Beast in _creatures.beasts.values():
		assert_has(bodies, beast, "the same animals")
	var in_field := _creatures.beasts.values().filter(
		func(beast: Beast) -> bool: return absf(beast.at.x) < 4.0 and absf(beast.at.y - 22.0) < 4.0
	)
	assert_eq(in_field.size(), 2)
	assert_gt(in_field[0].at.distance_to(in_field[1].at), 0.3, "not on top of each other")
	_animals(3, 0)
	_go(60.0)
	for beast: Beast in _creatures.beasts.values():
		assert_true(PenLife.INSIDE.has_point(_in_pen(beast)), "home again")
		assert_true(beast.is_there())


func test_in_fast_speed_they_stand_where_they_are() -> void:
	_animals(4, 4)
	_go(1.0)
	var fast := {"speed": {"mode": "fast", "until_tick": null, "until_text": null}}
	_tick += 500
	_animals(4, 4, fast)
	var before := _creatures.beasts.values().map(func(beast: Beast) -> Vector2: return beast.at)
	_go(5.0)
	assert_eq(_creatures.beasts.values().map(func(b: Beast) -> Vector2: return b.at), before)
	for beast: Beast in _creatures.beasts.values():
		assert_eq(beast.word(), "stand")
