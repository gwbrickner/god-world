extends "board_test.gd"
## The scholar's job, and the ideas they put on the board (decisions 0034 and 0036).

const Ideas := preload("res://ideas.gd")
const MessageSchemas := preload("res://message_schemas.gd")
const Thinking := preload("res://thinking.gd")

const WINDMILL := {"title": "a windmill", "reason": "The wind never stops on the hill."}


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


func _give(request: Dictionary, idea: Variant, tech: Variant = null) -> void:
	var body := {"re": request["request_id"], "villager_id": request["villager"]["id"]}
	body.merge({"status": "ok", "idea": idea, "reason": "I looked at the hill."})
	if tech != null:
		body["tech"] = tech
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
	assert_eq(_requests().size(), 2)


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
	_give(requests[0], WINDMILL)
	assert_eq(_open()[0]["title"], "a windmill")
	assert_eq(_open()[0]["reason"], WINDMILL["reason"])
	assert_eq(_askers(_open()[0]), ["mira"])
	_give(requests[1], WINDMILL.merged({"title": "A Windmill"}, true))
	assert_eq(_open().size(), 1, "it's there already")


func test_an_idea_that_leads_somewhere_helps_with_that_and_stays_off_the_board() -> void:
	for i in DAY:
		_world.step()
	var requests := _requests()
	var techs: Array = requests[0]["idea"]["techs"]
	assert_between(techs.size(), 1, 8)
	assert_eq(
		techs.map(func(t: Dictionary) -> int: return t.size()),
		techs.map(func(_t: Dictionary) -> int: return 3)
	)
	var id: String = techs[-1]["id"]
	var before: float = _world.techs.progress.get(id, 0.0)
	_give(requests[0], WINDMILL, id)
	assert_eq(_open(), [])
	assert_eq(_world.techs.progress[id], before + 120.0)
	var line := "Mira has an idea that could lead to %s: a windmill" % techs[-1]["label"].to_lower()
	assert_has(_world.chronicle.lines_since(-1, 200), line)
	_give(requests[1], WINDMILL, "something_unknown")
	assert_eq(_open()[0]["title"], "a windmill", "as if it had none")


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


func test_nobody_is_asked_while_the_board_is_full() -> void:
	for title: String in ["a boat", "a bridge", "a bell"]:
		_post_idea("ana", title)
	for i in DAY:
		_world.step()
	assert_eq(_requests(), [])


func test_every_thought_brings_a_tech_closer() -> void:
	_step_until(func() -> bool: return not _requests().is_empty())
	var before: Dictionary = _world.techs.progress.duplicate()
	_give(_requests()[0], null)
	var gained := 0.0
	for id: String in _world.techs.progress:
		gained += _world.techs.progress[id] - before.get(id, 0.0)
	assert_eq(gained, 40.0)
