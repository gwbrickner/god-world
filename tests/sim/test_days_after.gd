extends "people_case.gd"
## What one still sees after a wedding or a funeral (#470).

const DaysAfter := preload("res://client/days_after.gd")

const DAY := 1440


func _entry(kind: String, who: Array, tick: int, date := "spring day 1, year 1") -> Dictionary:
	return {"kind": kind, "villager_ids": who, "tick": tick, "date": date, "text": ""}


## Two houses side by side, and Tom and Ana live in the first one.
func _village(tick: int, history: Array, residents := ["ana", "tom"], year := 1) -> void:
	var well := {"id": "well", "label": "", "x": 26.5, "z": 9.0, "radius": 2.0, "provides": []}
	var places := [well]
	for i in 2:
		var house := {"id": "h%d" % i, "label": "", "x": 20.0 + i * 13.0, "z": 0.0, "radius": 4.0}
		places.append(house.merged({"provides": [], "building": "house", "w": 6, "d": 5}))
	_introduce({}, places)
	_model.history = history
	_tick = tick - 1
	var homes := [{"place": "h0", "beds": 4, "residents": residents}]
	var time := "summer day 1, year %d, 12:00" % year
	_snapshot({}, {"x": 9.0}, {"houses": homes, "time_text": time})
	_view._process(0.05)


func _count() -> int:
	return (
		_view
		. _big_days
		. _days_after
		. get_children()
		. filter(func(one: Node) -> bool: return not one.is_queued_for_deletion())
		. size()
	)


func _flags() -> Node3D:
	return _view._big_days._days_after._flags


## How many of the garland's parts show at a house: more with the years, and 0 without one.
func _garland_at(id: String) -> int:
	var hung: Node3D = _view.place_shapes[id].find_child("DoorGarland", true, false)
	if hung == null:
		return 0
	var parts := hung.find_children("*_lod0", "MeshInstance3D", true, false)
	return parts.filter(func(mesh: MeshInstance3D) -> bool: return mesh.visible).size()


func test_flags_for_some_days_and_a_garland_that_stays() -> void:
	var wedding := _entry("wedding", ["tom", "ana"], 100)
	_village(DAY, [wedding])
	assert_not_null(_flags())
	assert_gt(_flags().strings.size(), 1, "from the well to the houses, or between them")
	assert_eq(_view._big_days._days_after._share, 1.0, "they hung there when he came")
	assert_gt(_garland_at("h0"), 0)
	assert_eq(_garland_at("h1"), 0, "only where the couple lives")
	_village(10 * DAY, [wedding])
	_view._big_days._days_after._process(1.0)
	assert_between(_view._big_days._days_after._share, 0.5, 0.99, "one by one")
	_view._big_days._days_after._process(60.0)
	assert_null(_flags())
	assert_gt(_garland_at("h0"), 0, "the garland stays")


func test_flags_are_not_hung_up_again_for_nothing() -> void:
	_village(DAY, [_entry("wedding", ["tom", "ana"], 100)])
	var flags := _flags()
	var homes := [{"place": "h0", "beds": 4, "residents": ["ana", "tom", "elsie"]}]
	_snapshot({}, {"x": 9.0}, {"houses": homes, "time_text": "summer day 1, year 1, 13:00"})
	_view._process(0.05)
	assert_not_null(flags)
	assert_eq(_flags(), flags, "a birth is no reason")


func test_the_colours_of_both_families() -> void:
	var bands := {"tom": "blue", "ana": "green", "ben": "blue"}
	var band := func(id: String) -> String: return bands[id]
	assert_eq(DaysAfter.colours_for(["ana", "tom"], band), ["green", "blue"])
	var same := DaysAfter.colours_for(["ben", "tom"], band)
	assert_eq(same[0], "blue")
	assert_ne(same[1], "blue", "or all flags look the same")


func test_no_garland_where_they_live_apart() -> void:
	var wedding := _entry("wedding", ["tom", "ana"], 100)
	_village(10 * DAY, [wedding])
	assert_gt(_garland_at("h0"), 0)
	_village(11 * DAY, [wedding], ["ana"])
	assert_eq(_garland_at("h0"), 0)


func test_the_garland_gets_fuller_with_the_years() -> void:
	var wedding := _entry("wedding", ["tom", "ana"], 100)
	_village(10 * DAY, [wedding])
	var first := _garland_at("h0")
	_village(60 * DAY, [wedding], ["ana", "tom"], 4)
	assert_gt(_garland_at("h0"), first)
	assert_eq(DaysAfter.year_in("summer day 3, year 12, 21:30"), 12)
	assert_eq(DaysAfter.year_in("spring day 2, year 3"), 3, "as in the history")
	assert_eq(DaysAfter.year_in("something else"), 1)


func test_whoever_is_left_keeps_the_garland_as_it_was() -> void:
	var history := [_entry("wedding", ["tom", "ana"], 100)]
	_village(60 * DAY, history, ["ana", "tom"], 4)
	var then := _garland_at("h0")
	history.append(_entry("death", ["tom"], 60 * DAY, "summer day 1, year 4"))
	_village(200 * DAY, history, ["ana"], 9)
	assert_eq(_garland_at("h0"), then, "it doesn't grow any more")
	_village(210 * DAY, history, [], 9)
	assert_eq(_garland_at("h0"), 0, "and goes when nobody of them lives there")


func test_whoever_marries_again_has_the_newer_garland() -> void:
	var weddings := {
		["ana", "tom"]: _entry("wedding", ["ana", "tom"], 100),
		["ana", "ben"]: _entry("wedding", ["ana", "ben"], 9000, "summer day 1, year 6"),
	}
	var deaths := {["tom"]: _entry("death", ["tom"], 5000, "summer day 1, year 4")}
	assert_eq(DaysAfter.years_at({"h": ["ana", "ben"]}, weddings, deaths, 8), {"h": 2})
	assert_eq(DaysAfter.years_at({"h": ["ana"]}, weddings, deaths, 8), {}, "Ben has moved out")


func test_flowers_on_a_new_grave() -> void:
	var grave := {"id": "old", "name": "Old", "family": "a", "x": -20.0, "z": 5.0}
	_model.graves = [grave.merged({"cause": "old_age", "age": 70})]
	_village(DAY, [_entry("death", ["old"], 100)])
	var flowers := _count()
	assert_gt(flowers, 1)
	_village(8 * DAY, [_entry("death", ["old"], 100)])
	assert_eq(_count(), 0)


func test_every_model_for_a_big_day_is_in_the_game() -> void:
	var models := [
		"wreath", "door_garland", "garland", "pennant", "string", "banner_cloth", "lantern_boat"
	]
	var days: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://client/look/big_days.json")
	)
	for day: String in ["wedding", "funeral"]:
		for thing: Array in days[day]["things"]:
			models.append(thing[0])
	for model: String in models:
		assert_true(ResourceLoader.exists("res://models/medieval/%s.glb" % model), model)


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
