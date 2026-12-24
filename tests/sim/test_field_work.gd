extends "people_case.gd"
## People who work on a field, or make one (#646).

const Crowd := preload("res://client/crowd.gd")
const Gate := preload("res://client/gate.gd")


func _field() -> Dictionary:
	var field := {"id": "f", "label": "", "x": 0, "z": -20, "radius": 5, "provides": []}
	return field.merged({"building": "field", "w": 8, "d": 6})


func test_two_in_a_field_go_along_rows_of_their_own() -> void:
	_introduce({}, [_field()])
	var there := {"x": 0.0, "z": -14.5, "place": "f", "doing": "plant"}
	for i in 6:
		_snapshot(there, there.merged({"x": 0.4}, true))
		_wait(5.0)
	var seen := {"tom": {}, "ana": {}}
	var before := {"tom": _flat("tom"), "ana": _flat("ana")}
	for i in 40:
		_snapshot(there, there.merged({"x": 0.4}, true))
		_wait(5.0)
		for id: String in seen:
			var at := _flat(id)
			assert_true(Rect2(-4, -23, 8, 6).has_point(at), "inside")
			assert_almost_eq(at.y, before[id].y, 0.05, "in their row")
			seen[id][snappedf(at.x, 0.1)] = true
			assert_eq(_person(id).word(), "plant")
	assert_gt(absf(before["tom"].y - before["ana"].y), 0.9)
	for id: String in seen:
		assert_between(seen[id].size(), 4, 8, "along it and back")


func test_a_field_is_made_with_a_hoe_and_its_fence_with_a_hammer() -> void:
	_introduce({"tom": {"skin": 1, "hair": 1, "body": "adult"}})
	var site := _field().merged({"stage": 2, "progress": 0.8, "missing": {}, "builders": ["tom"]})
	site.merge({"stage_label": "turned soil", "look": 0})
	var there := {"x": 0.0, "z": -14.5, "place": "f", "doing": "build"}
	for i in 7:
		_snapshot(there, {}, {"projects": [site]})
		_wait(5.0)
	assert_eq(_person().word(), Person.HOE)
	assert_has(_person()._parts_for(Person.HOE), "hoe")
	assert_does_not_have(_person()._parts_for(Person.HOE), "mallet")
	site.merge({"stage": 1, "stage_label": "fence"}, true)
	for i in 3:
		_snapshot(there, {}, {"projects": [site]})
		_wait(5.0)
	assert_eq(_person().word(), "build")


## Nobody hammers on jars (#716).
func test_what_is_made_of_clay_is_shaped_by_hand() -> void:
	_introduce({"tom": {"skin": 1, "hair": 1, "body": "adult"}})
	var site := {"id": "s", "building": "clay_jars", "label": "", "x": 0.0, "z": -20.0, "w": 3}
	site.merge({"d": 2, "stage": 1, "stage_label": "jars", "progress": 0.6, "look": 0})
	site.merge({"missing": {}, "builders": ["tom"], "radius": 1.8})
	var there := {"x": 0.0, "z": -17.0, "place": "s", "doing": "build"}
	var words := {"tend": {"clay": 40, "wood": 5}, "build": {"wood": 10, "clay": 10}}
	for word: String in words:
		for i in 4:
			_snapshot(there, {}, {"projects": [site.merged({"cost": words[word]})]})
			_wait(5.0)
		assert_eq(_person().word(), word)
	assert_false(Crowd.is_made_of_clay({}), "an older sim")


func test_in_fast_speed_nobody_wanders_in_a_field() -> void:
	_introduce({}, [_field()])
	var there := {"x": 0.0, "z": -14.5, "place": "f", "doing": "plant"}
	var fast := {"speed": {"mode": "fast", "until_tick": null, "until_text": null}}
	for i in 12:
		_snapshot(there, {}, fast)
		_wait(1.0)
	var at := _flat()
	for i in 12:
		_snapshot(there, {}, fast)
		_wait(1.0)
	assert_almost_eq(_flat(), at, Vector2(0.01, 0.01))


## He was sent home just when he had stepped out of the gap, and went straight through the field.
func test_from_right_beside_the_fence_the_way_goes_around_it() -> void:
	_introduce({}, [_field()])
	_snapshot({})
	_wait(0.1)
	var gate := Gate.new(_view.place_shapes["f"], Vector2(8.0, 6.0))
	var fence := Rect2(-4, -23, 8, 6)
	for from: Vector2 in [Vector2(0.0, -16.8), Vector2(4.2, -20.0), Vector2(-4.1, -22.0)]:
		var at := from
		for step: Vector2 in gate.around(from, Vector2(0.0, -30.0)) + [Vector2(0.0, -30.0)]:
			for i in range(1, 21):
				assert_false(fence.has_point(at.lerp(step, i / 20.0)), "%s to %s" % [at, step])
			at = step


func test_after_the_harvest_there_is_stubble() -> void:
	var fields := []
	for id: String in ["a", "b"]:
		var at := {"id": id, "x": 0.0 if id == "a" else 20.0, "z": -20.0, "label": ""}
		at.merge({"building": "field", "w": 8, "d": 6, "look": 0, "radius": 5.0, "provides": []})
		fields.append(at)
	_introduce({}, fields)
	var shows := func(season: String, a: String, b: String) -> Array:
		var states := [{"place": "a", "state": a}, {"place": "b", "state": b}]
		_snapshot({}, {}, {"season": season, "season_day": 5, "year": 2, "fields": states})
		_wait(0.1)
		return ["a", "b"].map(
			func(id: String) -> bool: return _view.place_shapes[id].is_showing("stubble")
		)
	assert_eq(shows.call("autumn", "empty", "ripe"), [true, false], "also when he only comes then")
	assert_eq(shows.call("winter", "empty", "empty"), [false, false])
	assert_eq(shows.call("spring", "empty", "planted"), [false, false])
	assert_eq(shows.call("summer", "empty", "growing"), [false, false])
	assert_eq(shows.call("autumn", "empty", "ripe"), [false, false])
	assert_eq(shows.call("autumn", "empty", "empty"), [false, true], "nobody planted the first one")
