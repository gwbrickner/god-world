extends "board_test.gd"
## What a morning plan can ask the god for (decisions 0031, 0033 and 0036).

const MessageSchemas := preload("res://message_schemas.gd")


func test_a_plan_request_says_what_they_can_ask_for() -> void:
	var offer: Dictionary = _brain.request_of("mira")["proposals"]
	var ids: Array = offer["buildings"].map(func(b: Dictionary) -> String: return b["id"])
	assert_eq(
		ids,
		(
			["cart_shelter", "clay_jars", "drying_rack", "field", "hand_mill"]
			+ ["house", "storehouse", "workshop"]
		)
	)
	assert_has(offer["near"], {"id": "forest_1", "label": "The forest"})
	var storehouse: Dictionary = offer["buildings"][ids.find("storehouse")]
	assert_string_contains(storehouse["detail"], "2 builders, 30 wood")


func test_one_from_a_plan_reaches_the_clients() -> void:
	assert_eq(_open(), [])
	_ask("mira")
	var building := {
		"id": "request-1",
		"building": "storehouse",
		"near": "forest_1",
		"near_label": "The forest",
		"reason": REASON,
		"detail": "2 builders, 30 wood, 10 stone, about 1 work day",
	}
	var expected := {
		"kind": "building",
		"title": "A storehouse",
		"askers": [{"villager_id": "mira", "name": "Mira Holt"}],
		"status": "open",
		"can_grant": true,
	}
	assert_eq_deep(_open(), [building.merged(expected)])
	assert_eq(_villager("mira").goals.size(), 1, "the plan itself still counts")


func test_the_sim_checks_what_they_ask_for() -> void:
	_ask("mira", "bakery")
	_ask("tom", "castle")
	_ask("ana", "house", "moon")
	assert_eq(_open(), [])
	_ask("jory", "house", null)
	assert_does_not_have(_open()[0], "near_label")
	_ask("lise", "house")
	assert_eq(_open().size(), 1, "someone already asks for a house")


func test_only_a_few_can_be_open() -> void:
	_ask("mira", "house")
	_ask("tom", "storehouse")
	_ask("ana", "workshop")
	_ask("jory", "drying_rack")
	assert_eq(_open().size(), 3)
	var offer: Dictionary = _world.requests.offer(_villager("jory"), _world)
	assert_eq(offer["buildings"], [])
	assert_eq(offer["open"].size(), 3, "but they can still back one")
	assert_false(_world.requests.post_idea(_villager("ana"), "a windmill", REASON, _world))


func test_someone_with_an_open_one_can_not_ask_again() -> void:
	_ask("mira")
	for i in DAY:
		_world.step()
	assert_does_not_have(_brain.request_of("mira"), "proposals")
	assert_has(_brain.request_of("tom"), "proposals")


func test_an_offer_can_be_only_for_backing() -> void:
	_use_up_food()
	for building: String in ["drying_rack", "clay_jars", "house", "storehouse", "workshop"]:
		_finish(building)
	assert_eq(_world.requests.offer(_villager("tom"), _world), {})
	_post_idea()
	var offer: Dictionary = _world.requests.offer(_villager("tom"), _world)
	assert_eq(offer["buildings"], [], "the village lacks nothing")
	assert_does_not_have(offer, "village_needs")
	assert_eq(offer["open"][0]["title"], "a windmill to grind grain")


func test_the_adults_take_turns_one_a_morning() -> void:
	_start(1)
	var had_one := []
	var adults: Array = _world.entities_of("villager").filter(_world.routine.work.is_worker)
	for day in adults.size():
		assert_eq(_offered().size(), 1, "day %d" % day)
		had_one.append_array(_offered())
		for i in DAY:
			_world.step()
	had_one.sort()
	assert_eq(had_one, adults.map(func(v: Villager) -> String: return v.id))
	assert_eq(_offered(), [had_one[0]], "and then from the start")


func test_three_a_morning_are_three_different_ones() -> void:
	_start(3)
	var first := _offered()
	for i in DAY:
		_world.step()
	var second := _offered()
	assert_eq(first.size(), 3)
	assert_eq(second.size(), 3)
	for id: String in second:
		assert_does_not_have(first, id)


func test_children_and_elders_get_no_offer() -> void:
	_villager("tom").age = 8
	assert_eq(_world.requests.offer(_villager("tom"), _world), {})
	assert_ne(_world.requests.offer(_villager("ana"), _world), {})


func test_no_offer_when_the_village_lacks_nothing() -> void:
	_use_up_food()
	for building: String in ["drying_rack", "clay_jars", "house", "storehouse", "workshop"]:
		_finish(building)
	assert_eq(_world.requests.offer(_villager("tom"), _world), {})


func test_the_offer_says_what_the_village_lacks() -> void:
	_world.wilds.clear(_world.entities["food_store"].position, 45.0)  # the near trees are felled
	_world.wilds.harvest.recount(_world)
	_stock("wood", 156)
	_stock("stone", 74)  # the quarry is close by
	assert_eq(
		_needs(),
		[
			"The stores hold food for 3 days, and there's no field to grow more",
			"Every house has a family in it, and none is free",
			"Food in the stores spoils, and there's no drying rack",
			(
				"There are plenty of logs (156), but the nearest store, the food store, "
				+ "is a long walk from the forest, and there's no cart"
			),
			"There's no workshop, so nobody can make tools",
		]
	)


func test_five_needs_and_too_little_firewood_still_fit_the_contract() -> void:
	_stock("wood", 156)
	_stock("stone", 74)
	assert_eq(_needs().size(), 5)
	var winter := {"stock_from_day": 0, "wood_per_house": 1000}
	_world.cold._rules = _world.cold._rules.merged(winter, true)
	var needs := _needs()
	assert_eq(needs.size(), 5)
	assert_string_starts_with(needs[0], "There isn't enough firewood")
	_brain.got.clear()
	for i in DAY:
		_world.step()
		_stock("wood", 156)
	var request := _brain.request_of("tom")
	assert_eq(request["proposals"]["village_needs"].size(), 5)
	var message := {"v": 1, "type": "thought_request", "id": "sim-1", "tick": 1, "body": request}
	message = JSON.parse_string(JSON.stringify(message))
	assert_eq(MessageSchemas.new().check(message), "")


func test_a_need_goes_once_the_building_is_there() -> void:
	_use_up_food()
	_stock("wood", 156)
	for building: String in [
		"drying_rack", "clay_jars", "house", "storehouse", "workshop", "cart_shelter"
	]:
		_finish(building)
	assert_eq(_needs(), [])


func test_only_what_is_true_and_can_be_asked_for_is_a_need() -> void:
	_stock("wood", 30)  # less than the village wants
	_world.entities["food_store"].stock.erase("food")
	_ask("mira", "workshop", null)
	assert_eq(
		_needs(),
		[
			"The stores hold food for 0 days, and there's no field to grow more",
			"Every house has a family in it, and none is free",
		]
	)


## Down to what the village wants, since more than that would be far from the wild food. And
## that's enough for them, so they don't need a field.
func _use_up_food() -> void:
	_world.stores._change(_world.entities["food_store"].stock, "food", -40)
	_world.farming._rules = _world.farming._rules.merged({"food_days": 0.1}, true)
