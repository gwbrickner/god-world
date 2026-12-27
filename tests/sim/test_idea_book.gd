extends "board_test.gd"
## Three entries of the book of ideas go with a scholar's thought (#733).

const IdeaBook := preload("res://idea_book.gd")

const EVERYTHING := ["clay_jars", "storehouse", "drying_rack", "fishing_spot", "wood", "well"]

var _book := IdeaBook.new()


func _titles(kind: String, there := EVERYTHING) -> Array:
	return _book.examples(kind, there, _villager("mira"), _world).map(
		func(one: Dictionary) -> String: return one["title"]
	)


func test_they_answer_the_problem_and_grow_out_of_what_is_there() -> void:
	assert_has(_titles("spoiling"), "a cellar dug under the food store")
	assert_eq(_titles("spoiling", ["well"]), [], "nothing to dig it under")
	assert_eq(_titles("houses").size(), 3)
	assert_eq(_titles("houses", ["well"]), [], "nothing to build it on or with")
	assert_eq(_titles("food", ["well"]), ["a small garden for roots and cabbage"])
	assert_eq(_titles("children"), ["a swing on the big tree"])
	for wish: String in IdeaBook.NICE:
		assert_lt(IdeaBook.NICE[wish].length(), 160, "one line for the scholar")


func test_at_most_three_and_others_the_next_time() -> void:
	var four := []
	for title: String in ["a tall lookout", "a bell", "a boat", "a sundial"]:
		var entry := {"id": title, "title": title, "reason": "So.", "answers": "spoiling"}
		four.append(entry.merged({"grows_from": ["well"]}))
	_book._entries = four
	var seen := {}
	for i in 20:
		_world._tick += 60
		var titles := _titles("spoiling")
		assert_eq(titles.size(), 3)
		for title: String in titles:
			seen[title] = true
	assert_eq(seen.size(), 4)


func test_bad_ones_and_those_that_somebody_asked_for_are_left_out() -> void:
	for i in 20:
		_world._tick += 60
		assert_does_not_have(_titles("spoiling", ["food_store"]), "airtight storage bins")
	_post_idea("ana", "A cellar under the food store")
	assert_does_not_have(_titles("spoiling"), "a cellar dug under the food store")
