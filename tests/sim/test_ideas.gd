extends "board_test.gd"
## The scholar's job, and the ideas they put on the board (decisions 0034 and 0036).

const IdeaWords := preload("res://idea_words.gd")
const Ideas := preload("res://ideas.gd")
const MessageSchemas := preload("res://message_schemas.gd")
const Techs := preload("res://techs.gd")
const Thinking := preload("res://thinking.gd")

const WINDMILL := {"title": "a windmill", "reason": "The wind never stops on the hill."}
const BELL := {"title": "a bell", "reason": "Nobody hears me when supper is ready."}


func before_each() -> void:
	super()
	_listeners.clear()  # only one can hand out request ids
	var config := Content.load_object("config", "world")
	_listeners.append(Ideas.new(_world, Thoughts.new(_brain, config)))


func _scholars() -> Array:
	return _world.entities_of("villager").filter(
		func(villager: Villager) -> bool: return villager.job == "scholar"
	)


func _requests() -> Array:
	return (
		_brain
		. got
		. filter(func(m: Dictionary) -> bool: return m["type"] == "thought_request")
		. map(func(m: Dictionary) -> Dictionary: return m["body"])
		. filter(func(b: Dictionary) -> bool: return b["trigger"]["kind"] == "idea")
	)


func _step_until(is_done: Callable) -> void:
	for i in DAY:
		if is_done.call():
			return
		_world.step()
	fail_test("that never happened")


func _give(request: Dictionary, idea: Variant) -> void:
	var body := {"re": request["request_id"], "villager_id": request["villager"]["id"]}
	body.merge({"status": "ok", "idea": idea, "reason": "I looked at the hill."})
	_brain.received.emit(_world, "action_response", body)


func test_the_most_curious_adult_is_the_scholar() -> void:
	assert_eq(_scholars(), [_villager("mira")], "elsie is more curious, but a child")


func test_there_is_one_for_every_few_villagers() -> void:
	var config := Content.load_object("config", "world")
	for count: Array in [[4, 2], [9, 0]]:
		config["thinking"]["villagers_per_scholar"] = count[0]
		_world = NewWorld.create(config)
		assert_eq(NewWorld.populate(_world), "")
		_world.step()
		assert_eq(_scholars().size(), count[1])


func test_someone_the_god_made_a_scholar_counts() -> void:
	var order := {"scope": {"villagers": ["tom"]}, "action": "work_as", "target": "scholar"}
	assert_eq(Orders.new().hand_out(order, _world), "")
	for i in DAY:
		_world.step()
	assert_eq(_scholars(), [_villager("tom")])


func test_a_scholar_thinks_by_the_well_and_makes_nothing() -> void:
	var mira := _villager("mira")
	_step_until(func() -> bool: return mira.activity == "work" and not mira.is_walking())
	assert_eq(mira.place, "well")
	assert_eq(Messages.activity_text(mira, _world), "thinking by the well")
	assert_eq(mira.carrying, {})
	_step_until(func() -> bool: return not _world.routine.work.is_time(_world))
	_world.step()
	assert_ne(mira.activity, "work", "the working day is over")


func test_what_they_still_hold_goes_to_a_store_first() -> void:
	var mira := _villager("mira")
	mira.carrying = {"wood": 2}
	_step_until(func() -> bool: return mira.activity == "work" and mira.place == "well")
	assert_eq(mira.carrying, {})


func test_the_thoughts_are_spread_over_the_day() -> void:
	assert_eq(Thinking.times(2, 480, 960), [600, 840] as Array[int])
	assert_eq(Thinking.times(0, 480, 960), [] as Array[int])
	for i in DAY:
		_world.step()
	assert_eq(_requests().size(), 3, "Mira is curious and driven, so one more than the usual 2")


func test_a_scholar_who_is_lazy_and_set_in_their_ways_gets_fewer() -> void:
	_villager("mira").traits.merge({"curious": 0.0, "driven": 0.0}, true)
	for i in DAY:
		_world.step()
	assert_eq(_requests().size(), 1)


func test_the_request_says_what_is_wrong_and_what_is_known() -> void:
	_post_idea("ana", "A boat")
	_step_until(func() -> bool: return not _requests().is_empty())
	var request: Dictionary = _requests()[0]
	assert_eq([request["villager"]["id"], request["depth"]], ["mira", "deep"])
	var idea: Dictionary = request["idea"]
	assert_has(idea["problems"], "Every house has a family in it, and none is free")
	assert_lte(idea["problems"].size(), 4)
	var known := "\n".join(idea["known"])
	for line: String in ["buildings and places: ", "items: ", "on the board: A boat"]:
		assert_string_contains(known, line)
	for name: String in ["workshop", "wood", "the well"]:
		assert_eq(known.count(name), 1, name)
	assert_true(idea["known"].all(func(line: String) -> bool: return line.length() <= 160))
	assert_eq(MessageSchemas.new().check(_message(request)), "")


func _message(body: Dictionary) -> Dictionary:
	var message := {"v": 1, "type": "thought_request", "id": "sim-1", "tick": 1, "body": body}
	return JSON.parse_string(JSON.stringify(message))


func test_an_idea_goes_on_the_board_once() -> void:
	for i in DAY:
		_world.step()
	var requests := _requests()
	_give(requests[0], BELL)
	assert_eq(_open()[0]["title"], "a bell")
	assert_eq(_open()[0]["reason"], BELL["reason"])
	assert_eq(_askers(_open()[0]), ["mira"])
	_give(requests[1], BELL.merged({"title": "A Bell"}, true))
	assert_eq(_open().size(), 1, "it's there already")


func test_an_idea_that_leads_somewhere_helps_with_that_and_stays_off_the_board() -> void:
	for i in DAY:
		_world.step()
	var requests := _requests()
	assert_does_not_have(requests[0]["idea"], "techs", "nobody tells the scholar")
	var before: float = _world.techs.progress.get("pottery", 0.0)
	_give(requests[0], {"title": "Clay storage jars", "reason": "The grain gets wet."})
	assert_eq(_open(), [])
	assert_eq(_world.techs.progress["pottery"], before + 120.0)
	var line := "Mira has an idea that could lead to pottery: Clay storage jars"
	assert_has(_world.chronicle.lines_since(-1, 200), line)
	_give(requests[1], {"title": "More clay jars", "reason": "One is not enough."})
	assert_eq(_open()[0]["title"], "More clay jars", "once a season, and then the board")


func test_what_they_need_first_gets_the_points() -> void:
	for i in DAY:
		_world.step()
	_give(_requests()[0], WINDMILL)
	var line := "Mira has an idea that could lead to windmill: a windmill. First they need carpentry"
	assert_has(_world.chronicle.lines_since(-1, 200), line)
	assert_gte(_world.techs.progress["carpentry"], 120.0)


func test_real_ideas_find_what_they_are_about() -> void:
	# What the real model's scholars had in mind on staging, and what it's about.
	for row: Array in [
		["Clay storage jars for drying", "The berries rot.", "pottery"],
		["Raised clay storage", "Rats get into everything.", "pottery"],
		["Stone grinder for grain", "Our arms are tired.", "milling"],
		["Communal baking oven", "One fire for all of us.", "baking"],
		["A pen for goats", "They run into the fields.", "animal_husbandry"],
		["A smooth path for a cart", "The clay is heavy.", "the_wheel"],
		["Clay transport cart", "It would save many weary steps.", "the_wheel"],
		["Wheelbarrow for Clay Transport", "It's so far.", "the_wheel"],
		["Elevated food racks", "The food gets wet on the floor.", ""],
		["Shared workshop area", "We could all work together.", ""],
		["Food curing platform", "A raised place to dry the harvest.", ""],
	]:
		assert_eq(IdeaWords.tech_for(row[0], row[1]), row[2], row[0])


func test_common_words_match_nothing() -> void:
	for text: String in [
		"Mira would like that as well",
		"I saw a million stars last night",
		"a place where nobody forgets to rest",
		"it would alert us when a storm comes",
		"a bench where the old ones sit together",
		"we hide from the rain in the wrong house",
		"the smoke from our fires makes me cough",
		"a number of us are cold at night",
		"pending work should not wait for spring",
		"a potential home for a new family",
		"a well fed village sleeps well",
		"dry clothes for the children",
		"a bell to call everyone home",
	]:
		assert_eq(IdeaWords.tech_for(text, text), "", text)


func test_every_tech_has_words() -> void:
	for tech: Dictionary in Content.load_all("techs"):
		assert_gt(tech.get("words", []).size(), 0, tech["id"])
		assert_eq(IdeaWords.tech_for(tech["words"][0], ""), tech["id"])


func test_the_closest_to_done_comes_first() -> void:
	var can: Array = _world.techs.learnable()
	assert_gt(can.size(), 2)
	_world.techs.progress[can[2]] = 50.0
	assert_eq(_world.techs.closest()[0], can[2])
	assert_eq(_world.techs.closest()[1], can[0], "and then by id")


func test_no_idea_is_fine_too() -> void:
	_step_until(func() -> bool: return not _requests().is_empty())
	_give(_requests()[0], null)
	assert_eq(_open(), [])


## The village learns on, however long its god takes to answer (#439).
func test_with_a_full_board_they_think_about_learning() -> void:
	while not _world.requests.is_full():
		_post_idea("ana", "A wish %d" % _open().size())
	var on_board := _open().size()
	for i in DAY:
		_world.step()
	assert_eq(_requests().size(), 3, "as many as always")
	for request: Dictionary in _requests():
		var learn: Array = request["idea"]["learn"]
		assert_between(learn.size(), 1, 4)
		for one: Dictionary in learn:
			assert_has(_world.techs.learnable(), one["id"])
			assert_eq(one["line"], Techs.tech(one["id"])["line"])
		assert_eq(MessageSchemas.new().check(_message(request)), "")
	var before: float = _world.techs.progress.get("carpentry", 0.0)
	var tried := {"tech": "carpentry", "title": "a notch that holds", "reason": "Beams slip."}
	_give(_requests()[0], tried)
	assert_eq(_world.techs.progress["carpentry"], before + 120.0)
	assert_eq(_open().size(), on_board, "nothing goes on the board")
	var line := "Mira has an idea that could lead to carpentry: a notch that holds"
	assert_has(_world.chronicle.lines_since(-1, 200), line)
	_world.techs.known["carpentry"] = 1
	_give(_requests()[1], tried)
	assert_eq(_world.techs.progress["carpentry"], before + 120.0, "they've learned it since")


func test_about_every_second_time_it_is_about_learning() -> void:
	var learning := 0
	var mira := _villager("mira")
	for tick in 400:
		_world._tick = tick
		learning += int(not Ideas._to_learn(mira, _world).is_empty())
	assert_between(learning, 160, 240)
	for id: String in Techs.all_techs():
		_world.techs.known[id] = 1
	assert_eq(Ideas._to_learn(mira, _world), [], "nothing left to learn")


func test_every_thought_brings_a_tech_closer() -> void:
	_step_until(func() -> bool: return not _requests().is_empty())
	var before: Dictionary = _world.techs.progress.duplicate()
	_give(_requests()[0], null)
	var gained := 0.0
	for id: String in _world.techs.progress:
		gained += _world.techs.progress[id] - before.get(id, 0.0)
	assert_eq(gained, 40.0)
