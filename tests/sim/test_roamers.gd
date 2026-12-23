extends "people_case.gd"
## Dogs and geese in the app (#630).

const Beast := preload("res://client/beast.gd")
const Roamers := preload("res://client/roamers.gd")

const NOON := "summer day 5, year 1, 12:00"
const FAST := {"speed": {"mode": "fast", "until_tick": null, "until_text": null}}
const FRAME := 1.0 / 30.0

var _roamers: Roamers


func before_each() -> void:
	super()
	_introduce()
	_roamers = _view._creatures.roamers


func _dog(x: float, z: float) -> Dictionary:
	return {"id": "dog_1", "kind": "dog", "x": x, "z": z, "name": "Bello", "owner": "tom"}


func _goose(x: float, z: float) -> Dictionary:
	return {"id": "goose_1", "kind": "goose", "x": x, "z": z}


func _minute(animals: Array, tom := {}, more := {}) -> void:
	_snapshot(tom, {"x": -30.0}, {"animals": animals, "time_text": NOON}.merged(more, true))
	_view._process(0.0)


func _beast(id: String) -> Beast:
	return _roamers.beasts[id]


func _feet(id := "tom") -> Vector2:
	return _flat(id)


func test_every_animal_that_is_there_and_no_other() -> void:
	_minute([_dog(9.0, 1.0), _goose(-20.0, 10.0)])
	assert_eq(_roamers.beasts.keys(), ["dog_1", "goose_1"])
	assert_almost_eq(_beast("goose_1").at, Vector2(-20.0, 10.0), Vector2(0.01, 0.01))
	_minute([_goose(-20.0, 10.0)])
	assert_eq(_roamers.beasts.keys(), ["goose_1"])
	_snapshot({})
	_view._process(0.0)
	assert_eq(_roamers.beasts.size(), 0, "an older sim, or a village without any")


func test_a_dog_goes_along_with_its_person() -> void:
	_minute([_dog(9.0, 1.0)])
	_wait(2.0)
	assert_between(_beast("dog_1").at.distance_to(_feet()), 0.5, Roamers.FOLLOWS_FROM + 0.1)
	var last := _beast("dog_1").at
	for minute in 12:
		_minute([_dog(9.0 + minute, 1.0)], {"x": 8.0 + minute, "doing": "walk"})
		for i in 45:
			_wait(FRAME)
			var now := _beast("dog_1").at
			if now.distance_to(last) > (Roamers.FASTEST + 0.1) * FRAME:
				fail_test("it jumped %.2f m" % now.distance_to(last))
			last = now
	_wait(3.0)
	assert_lt(
		_beast("dog_1").at.distance_to(_feet()), Roamers.FOLLOWS_FROM + 0.1, "still with them"
	)
	assert_gt(_beast("dog_1").at.x, 14.0)


func test_while_its_person_is_indoors_it_is_where_the_sim_has_it() -> void:
	_minute([_dog(9.0, 1.0)], {"inside": true, "place": "h"})
	_wait(1.0)
	assert_almost_eq(_beast("dog_1").at, Vector2(9.0, 1.0), Vector2(0.05, 0.05))


func test_a_dog_never_loses_its_person_while_the_sim_has_it_elsewhere() -> void:
	_minute([_dog(9.0, 1.0)])
	_wait(1.0)
	for minute in 50:
		_minute([_dog(9.0, 1.0)], {"x": 8.0 + minute, "doing": "walk"})
		for i in 45:
			_wait(FRAME)
	_wait(3.0)
	assert_gt(_feet().x, 40.0, "that's far from where the sim has it")
	assert_lt(_beast("dog_1").at.distance_to(_feet()), Roamers.FOLLOWS_FROM + 0.1)


func test_when_the_app_opens_a_dog_is_beside_its_person() -> void:
	_minute([_dog(-20.0, 1.0)])
	_wait(0.2)
	assert_lt(_beast("dog_1").at.distance_to(_feet()), Roamers.FOLLOWS_FROM)


func test_a_dog_walks_to_where_the_sim_has_it_when_its_person_goes_in() -> void:
	_minute([_dog(-30.0, 1.0)])
	_wait(1.0)
	var last := _beast("dog_1").at
	_minute([_dog(-30.0, 1.0)], {"inside": true, "place": "h"})
	for i in 30 * 15:
		_wait(FRAME)
		var now := _beast("dog_1").at
		if now.distance_to(last) > (Roamers.FASTEST + 0.1) * FRAME:
			fail_test("it jumped %.2f m" % now.distance_to(last))
		last = now
	assert_almost_eq(last, Vector2(-30.0, 1.0), Vector2(0.1, 0.1))


func test_geese_go_where_the_sim_has_them_and_turn_to_whoever_comes_close() -> void:
	_minute([_goose(-20.0, 10.0)])
	_minute([_goose(-17.0, 10.0)])
	assert_almost_eq(_beast("goose_1").at.x, -20.0, 0.2, "it walks there")
	_wait(12.0)
	assert_almost_eq(_beast("goose_1").at, Vector2(-17.0, 10.0), Vector2(0.05, 0.05))
	_minute([_goose(9.0, 1.0)])
	_minute([_goose(9.0, 1.0)])
	_wait(14.0)
	var way := _feet() - _beast("goose_1").at
	var off := angle_difference(_beast("goose_1").facing, atan2(way.x, way.y))
	assert_lt(absf(off), 0.1, "it keeps an eye on Tom")


func test_in_fast_speed_they_stand_and_then_they_are_where_they_belong() -> void:
	_minute([_goose(-20.0, 10.0)])
	_minute([_goose(5.0, 30.0)], {}, FAST)
	_wait(1.0)
	assert_almost_eq(_beast("goose_1").at, Vector2(-20.0, 10.0), Vector2(0.01, 0.01))
	assert_eq(_beast("goose_1").word(), "stand")
	_minute([_goose(5.0, 30.0)])
	assert_almost_eq(_beast("goose_1").at, Vector2(5.0, 30.0), Vector2(0.05, 0.05))


func test_at_night_they_sleep() -> void:
	_minute([_goose(-20.0, 10.0)], {}, {"time_text": "summer day 5, year 1, 23:00"})
	_wait(0.2)
	assert_eq(_beast("goose_1").word(), "sleep")


func test_with_the_mouse_on_a_dog_one_reads_whose_it_is() -> void:
	_minute([_dog(9.0, 1.0), _goose(9.5, 1.5)])
	var camera: Camera3D = _view._camera
	camera.look_at_from_position(Vector3(9.0, 3.0, 6.0), Vector3(9.0, 0.3, 1.0))
	_wait(0.1)
	var mouse := camera.unproject_position(_beast("dog_1").feet() + Vector3.UP * 0.3)
	assert_true(_roamers.show_names(mouse, camera))
	var label: Label3D = _beast("dog_1").get_child(-1)
	assert_true(label.visible)
	assert_eq(label.text, "Bello, Tom's dog")
	assert_false(_roamers.show_names(Vector2.INF, camera))
	assert_false(label.visible)
