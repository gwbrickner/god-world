extends "people_case.gd"
## Animals that got out and are brought home (#630): a sheep on the rope, and hens in front.

const Beast := preload("res://client/beast.gd")
const Creatures := preload("res://client/creatures.gd")
const Lead := preload("res://client/look/lead.gd")
const PenLife := preload("res://client/pen_life.gd")
const People := preload("res://client/look/people.gd")

const NOON := "summer day 5, year 1, 12:00"
const FRAME := 1.0 / 30.0
const FIELD := Rect2(-4.0, 19.0, 8.0, 6.0)

var _creatures: Creatures


func before_each() -> void:
	super()
	_creatures = _view._creatures
	var pen := {"id": "pen_1", "label": "", "x": 0.0, "z": -20.0, "radius": 4.0, "provides": []}
	pen.merge({"building": "pen", "w": 6, "d": 5})
	var field := pen.merged({"id": "field_1", "building": "field", "x": 0.0, "z": 22.0}, true)
	field.merge({"w": 8, "d": 6, "radius": 5.0}, true)
	_introduce({"tom": {"skin": 1, "hair": 1, "body": "adult"}}, [pen, field])


## A minute with so many sheep and hens out, and Tom.
func _minute(out: Array, tom := {}, more := {}) -> void:
	var pen := {"place": "pen_1", "sheep": 3 - out[0], "chicken": 4 - out[1], "fence": 1.0}
	if out[0] + out[1] > 0:
		pen["loose"] = {"field": "field_1", "sheep": out[0], "chicken": out[1]}
	_snapshot(tom, {}, {"pens": [pen], "time_text": NOON}.merged(more, true))


func _loose(kind: String) -> Array:
	var found := []
	for id: String in _creatures.beasts:
		if "/%s/loose/" % kind in id:
			found.append(_creatures.beasts[id])
	return found


func _rope() -> Node:
	return People.skeleton(_person().model).get_node_or_null(Lead.NAME)


func _until_in_the_field(out: Array) -> void:
	_minute([0, 0], {"x": 7.0, "z": 22.0})
	_wait(0.2)
	for i in 14:
		_minute(out, {"x": 5.2, "z": 22.0, "place": "field_1", "doing": "tend"})
		_wait(5.0)


## He walks from the field to the pen, 1.2 metres a second. `each` is called for every step.
func _walk_home(out: Array, each: Callable) -> void:
	for i in 9:
		var z := maxf(22.0 - i * 6.0, -15.0)
		_minute(out, {"x": 5.2 - i * 0.6, "z": z, "doing": "lead_animal"})
		for k in 150:
			_wait(FRAME)
			each.call()


func test_a_sheep_goes_home_on_the_rope_in_his_own_steps() -> void:
	_until_in_the_field([2, 0])
	assert_null(_rope())
	var last := {}
	var tied := [0]
	_walk_home(
		[2, 0],
		func() -> void:
			tied[0] += int(_rope() != null)
			for beast: Beast in _loose("sheep"):
				var before: Vector2 = last.get(beast, beast.at)
				if beast.at.distance_to(before) > 2.7 * FRAME:
					fail_test("it jumped %.2f m" % beast.at.distance_to(before))
				last[beast] = beast.at
	)
	assert_gt(tied[0], 300)
	var sheep := _loose("sheep")
	assert_eq(sheep.size(), 2)
	assert_between(sheep[0].at.distance_to(_flat()), 0.7, 2.0, "right behind him")
	assert_gt(sheep[1].at.distance_to(_flat()), sheep[0].at.distance_to(_flat()))
	assert_eq(_person().word(), "lead_animal")
	_minute([0, 0], {"x": 0.4, "z": -15.0, "place": "pen_1", "doing": "tend"})
	_wait(0.1)
	assert_null(_rope(), "he lets go of it")
	for i in 5:
		_minute([0, 0], {"x": 0.4, "z": -15.0, "place": "pen_1", "doing": "tend"})
		_wait(5.0)
	assert_eq(_loose("sheep").size(), 0)
	for beast: Beast in _creatures.beasts.values():
		var at := Creatures._in_pen(beast.at, _view.place_shapes["pen_1"])
		assert_true(PenLife.INSIDE.has_point(at), "home again")


func test_hens_run_in_front_and_nobody_leads_them() -> void:
	_until_in_the_field([0, 2])
	var in_front := [0, 0]
	_walk_home(
		[0, 2],
		func() -> void:
			assert_null(_rope())
			for hen: Beast in _loose("chicken"):
				in_front[0] += int(hen.at.y < _flat().y)
				in_front[1] += 1
	)
	assert_gt(in_front[0], in_front[1] * 3 / 4)
	assert_eq(_person().word(), "walk", "without a hand behind him")


func test_in_fast_speed_there_is_no_rope() -> void:
	_until_in_the_field([1, 0])
	var fast := {"speed": {"mode": "fast", "until_tick": null, "until_text": null}}
	_minute([1, 0], {"x": 2.0, "z": 10.0, "doing": "lead_animal"}, fast)
	_wait(1.0)
	assert_null(_rope())


func test_whoever_stops_halfway_lets_them_go() -> void:
	_until_in_the_field([1, 0])
	for i in 3:
		_minute([1, 0], {"x": 5.2, "z": 20.0 - i * 6.0, "doing": "lead_animal"})
		_wait(5.0)
	assert_not_null(_rope())
	_minute([1, 0], {"x": 5.2, "z": 8.0, "doing": "eat"})
	_wait(0.1)
	assert_null(_rope())
	for i in 6:
		_minute([1, 0], {"x": 5.2, "z": 8.0, "doing": "eat"})
		_wait(5.0)
	assert_true(FIELD.has_point(_loose("sheep")[0].at), "back in the field, which is so nice")
