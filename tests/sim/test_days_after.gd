extends "people_case.gd"
## What one still sees after a wedding or a funeral (#470).

const DaysAfter := preload("res://client/days_after.gd")

const DAY := 1440


func _entry(kind: String, who: Array, tick: int, date := "spring day 1, year 1") -> Dictionary:
	return {"kind": kind, "villager_ids": who, "tick": tick, "date": date, "text": ""}


## Two houses side by side, and Tom and Ana live in the first one.
func _village(tick: int, history: Array, residents := ["ana", "tom"]) -> void:
	var places := []
	for i in 2:
		var house := {"id": "h%d" % i, "label": "", "x": 20.0 + i * 13.0, "z": 0.0, "radius": 4.0}
		places.append(house.merged({"provides": [], "building": "house", "w": 6, "d": 5}))
	_introduce({}, places)
	_model.history = history
	_tick = tick - 1
	var homes := [{"place": "h0", "beds": 4, "residents": residents}]
	var time := "summer day 1, year 1, 12:00"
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


func test_flags_for_some_days_and_a_garland_that_stays() -> void:
	var wedding := _entry("wedding", ["tom", "ana"], 100)
	_village(DAY, [wedding])
	assert_eq(_count(), 2, "flags from house to house, and a garland")
	_village(10 * DAY, [wedding])
	assert_eq(_count(), 1, "the garland")


func test_only_where_both_still_live() -> void:
	_village(10 * DAY, [_entry("wedding", ["tom", "ana"], 100)], ["ana"])
	assert_eq(_count(), 0)


func test_the_garland_gets_fuller_with_the_years() -> void:
	var couple := ["ana", "tom"]
	assert_eq(DaysAfter.homes_of([couple], {"h": ["tom", "elsie", "ana"]}), {couple: "h"})
	assert_eq(DaysAfter.year_in("summer day 3, year 12, 21:30"), 12)
	assert_eq(DaysAfter.year_in("spring day 2, year 3"), 3, "as in the history")
	assert_eq(DaysAfter.year_in("something else"), 1)


func test_flowers_on_a_new_grave() -> void:
	var grave := {"id": "old", "name": "Old", "family": "a", "x": -20.0, "z": 5.0}
	_model.graves = [grave.merged({"cause": "old_age", "age": 70})]
	_village(DAY, [_entry("death", ["old"], 100)])
	var flowers := _count()
	assert_gt(flowers, 1)
	_village(8 * DAY, [_entry("death", ["old"], 100)])
	assert_eq(_count(), 0)


func test_strings_go_from_wall_to_wall_and_never_through_a_house() -> void:
	var rooms := [Rect2(0, 0, 4, 4), Rect2(10, 0, 4, 4), Rect2(20, 0, 4, 4)]
	var strings := DaysAfter.strings_between(rooms)
	assert_eq(strings.size(), 2)
	assert_eq([strings[0][2], strings[0][3]], [Vector2(4, 2), Vector2(10, 2)])
	var far := [Rect2(0, 0, 4, 4), Rect2(40, 0, 4, 4)]
	assert_eq(DaysAfter.strings_between(far), [])


func test_every_model_for_a_big_day_is_in_the_game() -> void:
	var models := ["wreath", "garland", "pennant", "string", "banner_cloth", "lantern_boat"]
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
