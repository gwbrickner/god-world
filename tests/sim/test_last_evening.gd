extends "people_case.gd"
## Somebody old says goodbye, in the app (#533). The look has tests of its own.

const Farewell := preload("res://client/look/farewell.gd")
const Crowd := preload("res://client/crowd.gd")
const GestureLayer := preload("res://client/look/gesture_layer.gd")
const People := preload("res://client/look/people.gd")
const LastEvening := preload("res://client/last_evening.gd")
const Remembered := preload("res://client/look/remembered.gd")

const WELL := {"id": "well", "label": "", "x": 0.0, "z": 0.0, "radius": 2.0, "provides": []}
const TIME := "summer day 5, year 1, 20:00"
const FAST := {"speed": {"mode": "fast", "until_tick": null, "until_text": null}}

var _evening: LastEvening


func before_each() -> void:
	super()
	var house := {"id": "h", "label": "", "x": 20.0, "z": 0.0, "radius": 4.0, "provides": []}
	_introduce({}, [WELL, house.merged({"building": "house", "w": 6, "d": 5})])
	for id: String in ["tom", "ana"]:
		_model.people[id] = {"name": id.capitalize(), "family": id, "age": 80, "partner": null}
	_evening = _view._last_evening
	_minute({"x": 2.5, "z": 1.0})
	_view._camera.look_at_from_position(Vector3(0, 6, 14), Vector3.ZERO)
	_view._camera.was_moved = true


## Tom at the well, and Ana a few steps away.
func _minute(tom: Dictionary, more := {}) -> void:
	_snapshot(tom, {"x": -3.0, "z": 2.0}, {"time_text": TIME}.merged(more, true))
	_view._process(0.0)


## Tom sits there, and it happens in so many minutes.
func _soon(more := {}, tom := {}) -> void:
	var entry := {"villager_id": "tom", "at_tick": _tick + 2, "place": "well", "is_inside": false}
	var there := {"x": 2.5, "z": 1.0, "place": "well", "doing": "sit"}
	_minute(there.merged(tom, true), {"farewell": entry.merged(more, true)})


## He's gone from the snapshot, and the history knows it.
func _now(more := {}, where := "well") -> void:
	var entry := {"kind": "death", "tick": _tick + 1, "villager_ids": ["tom"], "where": where}
	_model.history = _model.history + [entry.merged({"text": "", "date": "summer day 5, year 1"})]
	_model.people["tom"]["died"] = {"date": "summer day 5, year 1", "cause": "old_age"}
	_tick += 1
	var ana := {"id": "ana", "x": -3.0, "z": 2.0, "activity": "", "needs": {}}
	var body := {"time_text": TIME, "speed": SPEED, "villagers": [ana]}
	_model.apply("snapshot", body.merged(more, true), _tick)
	_view._process(0.0)


func test_they_sit_on_the_bench_and_others_make_room() -> void:
	_soon()
	assert_true(_view._bench.is_needed)
	_wait(20.0)
	var stand := LastEvening.place_for(
		"well", _model, _view.place_shapes, _view._surroundings.square
	)
	assert_almost_eq(_flat(), stand.at, Vector2(0.02, 0.02))
	assert_eq(_person().word(), "sit")


func test_they_stay_for_the_seconds_that_it_takes() -> void:
	_soon()
	_wait(20.0)
	var body := _person()
	var at := body.position
	_now()
	assert_eq(_evening._person, body, "the same one, though the snapshot has nobody any more")
	assert_eq(body.word(), "drift_off")
	assert_almost_eq(body.position, at, Vector3.ONE * 0.05, "where they sat")
	assert_false("tom" in _view.bodies)
	_wait(Farewell.FADED_AT + 0.2)
	assert_null(_evening._person)
	assert_eq(_evening.farewells.keys(), ["tom"], "something of theirs stays")


func test_whoever_is_near_looks_up() -> void:
	_soon()
	_now()
	_wait(Farewell.NOTICED_AT - 0.3)
	assert_eq(_view._crowd._poses["ana"].reaction, "")
	_wait(0.5)
	var pose: Object = _view._crowd._poses["ana"]
	assert_gt(pose.looks_for, 0.0)
	_wait(2.0)
	var way := _evening.farewells["tom"].place_at(0.0) - _view.bodies["ana"].position
	var off := angle_difference(_view.bodies["ana"].rotation.y, atan2(way.x, way.z))
	assert_lt(absf(off), 0.2)


func test_they_look_until_the_light_is_there() -> void:
	_soon()
	_now()
	_wait(Farewell.NOTICED_AT + 1.5)
	var ana := _person("ana")
	var layer := People.skeleton(ana._body).get_node_or_null(GestureLayer.NAME) as GestureLayer
	assert_not_null(layer, "she looks up")
	var long: Dictionary = ana._people.gestures.data[Crowd.LOOK_UP_LONG]
	assert_same(layer._move, long)
	assert_almost_eq(float(long["seconds"]), Farewell.SECONDS - Farewell.NOTICED_AT, 0.01)
	_wait(Farewell.SECONDS - Farewell.NOTICED_AT - 3.5)
	assert_gt(_view._crowd._poses["ana"].looks_for, 0.0, "she's still turned there")
	_wait(6.0)
	assert_lt(_view._crowd._poses["ana"].looks_for, 0.0, "and then she isn't")


## Whoever is too old to work still has the trade that they had all their life.
func test_the_light_flies_to_the_same_stars_that_the_grave_has() -> void:
	_soon({}, {"trade": "fisher", "job": ""})
	_now()
	var stars: Object = _view._stars
	var tonight: Dictionary = stars._lately["tom"]
	var way: Vector3 = stars._stars.ways["tom"]
	assert_eq(Remembered.shape_of(tonight), Remembered.shape_of({"id": "tom", "trade": "fisher"}))
	assert_ne(Remembered.shape_of(tonight), Remembered.shape_of({"id": "tom"}), "not just anything")
	var grave := {"id": "tom", "name": "Tom", "age": 80, "tick": 1, "cause": "old_age"}
	_model.graves = [grave.merged({"x": 9.0, "z": 9.0, "trade": "fisher"})]
	stars._show_dead(_model)
	assert_eq(stars._stars.ways["tom"], way, "in the same place")
	assert_eq(Remembered.shape_of(_model.graves[0]), Remembered.shape_of(tonight))


func test_their_star_waits_for_the_light() -> void:
	_soon()
	_now()
	assert_true("tom" in _view._stars._lately)
	assert_true("tom" in _view._stars._stars.ways)
	_model.graves = [
		{"id": "tom", "name": "Tom", "age": 80, "tick": 1, "cause": "old_age", "x": 9.0, "z": 9.0}
	]
	_view._stars._show_dead(_model)
	assert_false("tom" in _view._stars._lately, "from now on by the grave")


func test_what_stays_is_there_until_the_funeral() -> void:
	_soon()
	_now()
	_wait(1.0)
	assert_eq(_evening.farewells.size(), 1)
	_model.graves = [
		{"id": "tom", "name": "Tom", "age": 80, "tick": 1, "cause": "old_age", "x": 9.0, "z": 9.0}
	]
	_evening._light = null  # it has long gone up
	_view._process(0.0)
	assert_eq(_evening.farewells.size(), 0)


func test_in_bed_the_light_comes_out_of_the_roof() -> void:
	_soon({"is_inside": true, "place": ""}, {"inside": true, "place": "h", "x": 20.0})
	_now({}, "h")
	assert_null(_evening._person)
	var house: Node3D = _view.place_shapes["h"]
	var from: Vector3 = _evening._light.place_at(0.0)
	assert_almost_eq(from, house.position + Vector3.UP * house.size().end.y, Vector3.ONE * 0.5)


func test_in_fast_speed_there_is_only_what_stays() -> void:
	_soon()
	_now(FAST)
	assert_null(_evening._person)
	assert_null(_evening._light)
	assert_eq(_evening.farewells.keys(), ["tom"])


func test_whoever_connects_later_finds_what_stays() -> void:
	_soon()
	_now()
	_model.visit += 1
	_evening.use_library(_view._library)
	_view._process(0.0)
	assert_eq(_evening.farewells.keys(), ["tom"])
	assert_not_null(_evening.farewells["tom"].left_behind)


func test_who_dies_of_hunger_leaves_nothing_there() -> void:
	_now()
	_model.people["tom"]["died"]["cause"] = "hunger"
	_model.people_version += 1
	_view._process(0.0)
	assert_eq(_evening.farewells.size(), 0)


func test_who_is_healed_just_gets_up() -> void:
	_soon()
	_wait(1.0)
	_minute({"x": 2.5, "z": 1.0, "place": "well"})
	assert_eq(_view._crowd._last_seat.size(), 0)
	assert_false(_view._bench.is_needed)
	assert_true("tom" in _view.bodies)


## Tom's light is on its way, and his stars are dark.
func _fly() -> void:
	_soon()
	_now()
	_wait(0.5)
	assert_lt(_view._stars._stars._expected["tom"], 0.0, "dark until it's there")


func test_his_stars_light_up_when_he_goes_on_to_fast_speed() -> void:
	_fly()
	_now(FAST)
	assert_gte(_view._stars._stars._expected.get("tom", 0.0), 0.0)


func test_his_stars_light_up_after_connecting_again() -> void:
	_fly()
	_model.visit += 1
	_view._process(0.0)
	assert_gte(_view._stars._stars._expected.get("tom", 0.0), 0.0)


func test_his_stars_light_up_when_the_models_are_loaded_again() -> void:
	_fly()
	_evening.use_library(_view._library)
	_view._process(0.0)
	assert_gte(_view._stars._stars._expected.get("tom", 0.0), 0.0)
