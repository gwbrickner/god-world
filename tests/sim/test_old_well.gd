extends "people_case.gd"
## The well that remembers, in the app (#533).

const WELL := {"id": "well", "label": "The well", "x": 0.0, "z": 0.0, "radius": 2.0}
const CAMPFIRE := {"looks_like": "campfire", "label": "The campfire"}


func _dug(number: int, x: float) -> Dictionary:
	var well := {"id": "dug_well_%d" % number, "label": "well", "building": "dug_well"}
	return well.merged({"x": x, "z": 12.0, "radius": 1.5, "w": 2, "d": 2, "provides": []})


func _entry(kind: String, tick: int, more := {}) -> Dictionary:
	var date := "spring day %d, year 1" % (tick / 1440 + 1)
	var entry := {"kind": kind, "tick": tick, "date": date, "text": "%s %d" % [kind, tick]}
	return entry.merged({"villager_ids": []}).merged(more)


func _village(places: Array, year := 1) -> void:
	_introduce({}, places)
	_snapshot({}, {}, {"time_text": "spring day 2, year %d, 12:00" % year})
	_view._process(0.05)


func _tell(entries: Array, more := {}) -> void:
	_model.apply("history", {"entries": entries}.merged(more), _tick)
	_view._process(0.05)


func _kinds() -> Array:
	return _view._old_well._signs.map(func(entry: Dictionary) -> String: return entry["text"])


func test_births_and_weddings_are_signs_in_the_wells_stones() -> void:
	_village([WELL.merged({"provides": []})])
	_tell([_entry("birth", 10), _entry("death", 20), _entry("wedding", 30)])
	assert_eq(_view._old_well.shape(), _view.place_shapes["well"])
	assert_eq(_kinds(), ["birth 10", "wedding 30"])
	_tell([_entry("birth", 40)])
	assert_eq(_kinds(), ["birth 10", "wedding 30", "birth 40"])


func test_a_long_history_waits_until_all_of_it_is_there() -> void:
	_village([WELL.merged({"provides": []})])
	_tell([_entry("birth", 50)], {"more": true})
	assert_null(_view._old_well.shape(), "the oldest signs come first, so it has to wait")
	_tell([_entry("wedding", 30)], {"older": true, "more": true})
	_tell([_entry("birth", 10)], {"older": true})
	assert_eq(_kinds(), ["birth 10", "wedding 30", "birth 50"])
	_tell([_entry("birth", 60)])
	assert_eq(_kinds().size(), 4)


func test_after_a_shipwreck_it_is_the_first_well_they_dig() -> void:
	var fire := WELL.merged(CAMPFIRE, true).merged({"provides": []})
	var before := [_entry("birth", 10), _entry("wedding", 20)]
	_village([fire])
	_tell(before)
	assert_null(_view._old_well.shape(), "nobody carves signs into a fire")
	_village([fire, _dug(1, 10.0), _dug(2, -10.0)])
	assert_null(_view._old_well.shape(), "nobody knows yet which was first")
	_tell(
		[_entry("first", 90, {"where": "dug_well_2"}), _entry("built", 95, {"where": "dug_well_1"})]
	)
	assert_eq(_view._old_well.shape(), _view.place_shapes["dug_well_2"])
	assert_eq(_kinds(), ["birth 10", "wedding 20"], "also those from before there was a well")


func test_the_rim_wears_down_with_the_years() -> void:
	_village([WELL.merged({"provides": []})])
	_tell([_entry("birth", 10)])
	var rim: MeshInstance3D = _view.place_shapes["well"].find_child("rim_lod0", true, false)
	var new_mesh := rim.mesh
	_village([WELL.merged({"provides": []})], 30)
	assert_ne(rim.mesh, new_mesh)


func test_one_can_read_who_a_sign_is_for() -> void:
	_village([WELL.merged({"provides": []})])
	_tell([_entry("birth", 10), _entry("wedding", 2000)])
	var well: Node3D = _view.place_shapes["well"]
	for i in 2:
		var there: Transform3D = well.global_transform * _view._old_well._worn._places[i]
		var out := (there.origin - well.global_position) * Vector3(1.0, 0.0, 1.0)
		var from := there.origin + out.normalized() * 3.0
		var words: String = _view._old_well.sign_on_line(from, -out.normalized())
		assert_eq(
			words, ["birth 10, spring day 1, year 1", "wedding 2000, spring day 2, year 1"][i]
		)
	assert_eq(_view._old_well.sign_on_line(Vector3(0.0, 9.0, 5.0), Vector3.UP), "")


func test_a_well_dug_later_is_new_when_they_dig_it() -> void:
	var fire := WELL.merged(CAMPFIRE, true).merged({"provides": []})
	var places := [fire, _dug(1, 10.0)]
	var dug := {"where": "dug_well_1", "date": "summer day 3, year 30"}
	_village(places, 30)
	_tell([_entry("first", 90).merged(dug, true)])
	var rim: MeshInstance3D = _view.place_shapes["dug_well_1"].find_child("rim_lod0", true, false)
	var worn: Node3D = _view._old_well._worn
	assert_true(rim.mesh in worn._whole, "though the village is thirty years old")
	_village(places, 31)
	assert_false(rim.mesh in worn._whole, "a year later it isn't new any more")
