extends "board_test.gd"
## The request board: backing, ideas and the god's answers (decision 0036).


func test_approving_makes_a_site_with_builders() -> void:
	# something for builders to work with (#372)
	_world.stores._change(_world.entities["food_store"].stock, "wood", 40)
	_ask("mira")
	_world.requests.answer("request-1", "yes", _world)
	assert_eq(_open(), [])
	assert_eq(Construction.sites(_world).size(), 1)
	assert_eq(_memories(), [[["mira"], "The god said yes to the storehouse"]])
	_world.step()
	var builders := _world.entities_of("villager").filter(
		func(villager: Villager) -> bool: return villager.job == "builder"
	)
	assert_eq(builders.size(), 2, "the same morning")
	_world.requests.answer("request-1", "yes", _world)
	assert_eq(Construction.sites(_world).size(), 1, "a second click does nothing")


func test_who_asked_remembers_when_he_stops_it_again() -> void:
	_ask("mira")
	_world.requests.answer("request-1", "yes", _world)
	var order := {"id": 9, "action": "cancel_building", "target": "storehouse_1"}
	order["scope"] = {"all": true}
	Orders.new()._rule_on_building(order, _world)
	assert_eq(Construction.sites(_world), [])
	var line := "The god had the work on the storehouse stopped"
	assert_eq(_memories()[-1], [["mira"], line])
	assert_eq(_world.chronicle.lines_since(-1, 9).count(line), 1)
	assert_eq(_world.chronicle.history, [], "nothing was made")


func test_turning_one_down_is_remembered() -> void:
	_ask("mira")
	_world.requests.answer("request-1", "no", _world)
	assert_eq(_open(), [])
	assert_eq(Construction.sites(_world), [])
	assert_eq(_memories(), [[["mira"], "The god said no to the storehouse"]])


func test_an_unanswered_one_closes_after_a_few_days() -> void:
	_ask("mira")
	while _world.calendar.days_elapsed(_world.tick) < 3:
		assert_eq(_open().size(), 1)
		for i in 60:
			_world.step()
	assert_eq(_open(), [])
	assert_eq(_memories(), [])


func test_one_that_makes_no_sense_anymore_can_not_be_granted() -> void:
	_ask("mira")
	var spot := Construction.find_site("storehouse", null, _world)
	Construction.begin("storehouse", spot, _world)  # Graeson ordered one himself
	_world.requests.answer("request-1", "yes", _world)
	assert_eq(Construction.sites(_world).size(), 1, "a yes that isn't possible does nothing")
	assert_false(_open()[0]["can_grant"])
	assert_eq(_memories(), [])


func test_it_closes_by_itself_within_the_hour() -> void:
	_ask("mira")
	var spot := Construction.find_site("storehouse", null, _world)
	Construction.begin("storehouse", spot, _world)
	for i in 60:
		_world.step()
	assert_eq(_open(), [])


func test_backing_adds_a_villager_once() -> void:
	_ask("mira")
	_back("tom", "request-1")
	_back("tom", "request-1")
	_back("mira", "request-1")
	_back("ana", "request-9")
	assert_eq(_askers(_open()[0]), ["mira", "tom"])
	assert_eq(_villager("tom").goals.size(), 1, "the plan itself still counts")
	_world.requests.answer("request-1", "no", _world)
	assert_eq(_memories(), [[["mira", "tom"], "The god said no to the storehouse"]])


func test_a_later_plan_can_back_what_is_open() -> void:
	_ask("mira")
	_post_idea()
	_world.requests.answer("request-2", "build_it", _world)
	var listed := {"id": "request-1", "title": "A storehouse", "backers": 1}
	assert_eq(_world.requests.offer(_villager("tom"), _world)["open"], [listed], "only open ones")
	assert_does_not_have(_world.requests.offer(_villager("mira"), _world), "open", "it's hers")
	_back("tom", "request-1")
	assert_does_not_have(_world.requests.offer(_villager("tom"), _world), "open")


func test_an_idea_says_all_that_its_issue_needs() -> void:
	_villager("ana").job = "builder"
	_post_idea()
	_back("tom", "request-1")
	var idea: Dictionary = _open()[0]
	assert_eq([idea["kind"], idea["status"], idea["can_grant"]], ["idea", "open", false])
	assert_does_not_have(idea, "building")
	var lines := [
		"Ana Reed (builder) asked for: a windmill to grind grain",
		"Why: My arms hurt.",
		"Backed by: Tom Holt",
		"Village: the first village",
		"Era: medieval",
		"request: %s/request-1" % _world.world_id,
	]
	assert_eq(idea["issue_text"], "\n\n".join(lines))


func test_build_it_is_only_for_ideas_and_yes_only_for_buildings() -> void:
	_post_idea()
	_ask("mira")
	_world.requests.answer("request-1", "yes", _world)
	_world.requests.answer("request-2", "build_it", _world)
	_world.requests.answer("request-7", "no", _world)
	assert_eq(_open().map(func(r: Dictionary) -> String: return r["status"]), ["open", "open"])
	assert_eq(_memories(), [])
	_world.requests.answer("request-1", "build_it", _world)
	assert_eq(_open()[0]["status"], "being_made")
	var memory := [["ana"], "The god will make a windmill to grind grain"]
	assert_eq(_memories(), [memory])
	_world.requests.answer("request-1", "no", _world)
	assert_eq(_open().size(), 2, "it's answered already")


func test_ideas_do_not_expire_and_what_is_being_made_leaves_room() -> void:
	for title: String in ["a windmill", "a boat", "a bridge"]:
		_post_idea("ana", title)
	assert_false(_world.requests.post_idea(_villager("tom"), "a tower", REASON, _world))
	_world.requests.answer("request-2", "build_it", _world)
	_post_idea("tom", "a tower")
	for i in 5 * DAY:
		_world.step()
	assert_eq(_open().size(), 4)


func test_the_board_survives_a_save() -> void:
	_ask("mira")
	_back("tom", "request-1")
	_post_idea()
	_post_idea("lise", "a boat")
	_world.requests.answer("request-2", "build_it", _world)
	_world.requests.answer("request-3", "no", _world)
	var store := SaveStore.new("user://test_requests")
	assert_true(store.write(_world), store.error)
	var loaded := NewWorld.create(Content.load_object("config", "world"))
	assert_eq(loaded.restore(store.read(store.path_for(_world.world_id))), "")
	assert_eq_deep(loaded.requests.save_rows(), _world.requests.save_rows())
	assert_eq(loaded.requests.save_rows().size(), 2)
	loaded.requests.post_idea(loaded.entities["ana"], "a tower", REASON, loaded)
	assert_eq(loaded.requests.board[-1]["id"], "request-4", "no id is used twice")


func _fulfilment(request: String, more := {}) -> Dictionary:
	var line := "The god made the windmill"
	var made := {"world": _world.world_id, "request": request, "made": ["windmill"], "line": line}
	return made.merged(more, true)


func test_what_is_made_leaves_the_board_and_the_askers_hear_once() -> void:
	_post_idea()
	_back("tom", "request-1")
	_world.requests.answer("request-1", "build_it", _world)
	var before := _memories().size()
	assert_true(_world.requests.close_made([_fulfilment("request-1")], _world))
	assert_eq(_open(), [])
	assert_eq(_memories().slice(before), [[["ana", "tom"], "The god made the windmill"]])
	assert_false(_world.requests.close_made([_fulfilment("request-1")], _world), "a later start")
	assert_eq(_memories().size(), before + 1)


func test_a_fulfilment_that_matches_nothing_does_nothing() -> void:
	_post_idea("ana", "a windmill")
	_post_idea("tom", "a boat")
	_world.requests.answer("request-1", "build_it", _world)
	var before := _memories().size()
	var others := [
		_fulfilment("request-1", {"world": "another"}),
		_fulfilment("request-2"),  # nobody has said "build it" yet
		_fulfilment("request-9"),
	]
	assert_false(_world.requests.close_made(others, _world))
	assert_eq(_open().size(), 2)
	assert_eq(_memories().size(), before)
