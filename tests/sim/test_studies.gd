extends "board_test.gd"
## A scholar's question that lasts for days (#733): they watch, and then they think.

const Ideas := preload("res://ideas.gd")
const MessageSchemas := preload("res://message_schemas.gd")
const Studies := preload("res://studies.gd")

var _mira: Villager


func before_each() -> void:
	super()
	_listeners.clear()  # only one can hand out request ids
	var config := Content.load_object("config", "world")
	_listeners.append(Ideas.new(_world, Thoughts.new(_brain, config)))
	_mira = _world.entities["mira"]


func _ideas() -> Array:
	var found := []
	for message: Dictionary in _brain.got:
		var body: Dictionary = message["body"]
		if message["type"] == "thought_request" and body["trigger"]["kind"] == "idea":
			if "learn" not in body["idea"]:
				found.append(body)
	return found


func _step_until(is_done: Callable) -> void:
	for i in DAY * 4:
		if is_done.call():
			return
		_world.step()
	fail_test("that never happened")


func _card(villager: Villager) -> Dictionary:
	return Messages.villager_detail(_world, "re", villager.id)["villager"]


func _question(kind: String, where: String) -> Dictionary:
	return {"line": "It's bad", "kind": kind, "where": where, "share": 1.0}


func test_they_watch_for_a_day_and_think_about_the_same_on_the_next() -> void:
	_step_until(func() -> bool: return _world.studies.has_one(_mira))
	var study: Dictionary = _world.studies.going["mira"]
	assert_eq(study["step"], Studies.LOOK)
	assert_eq(_ideas(), [], "no idea before they've looked")
	var line: String = study["line"]
	var began: int = study["day"]
	_step_until(func() -> bool: return not _ideas().is_empty())
	assert_eq(_ideas()[0]["idea"]["problems"], [line])
	assert_gte(_world.calendar.days_elapsed(_world.tick), began + 1)


func test_they_stand_where_the_trouble_is() -> void:
	_step_until(func() -> bool: return _mira.task.get("id") == "think")
	_world.studies.going.clear()
	_world.studies.begin(_mira, [_question("far_store", "quarry_1")], _world)
	_mira.task = {}
	_step_until(func() -> bool: return _mira.place == "quarry_1" and not _mira.is_walking())
	assert_eq(Messages.activity_text(_mira, _world), "watching the quarry closely")
	_world.studies.going["mira"]["step"] = Studies.THINK
	assert_eq(Messages.activity_text(_mira, _world), "thinking by the quarry")


func test_a_question_on_the_way_to_the_well_takes_them_elsewhere() -> void:
	_step_until(func() -> bool: return _mira.task.get("id") == "think")
	_world.studies.going.clear()
	_mira.task["target"] = "well"
	_step_until(func() -> bool: return _mira.place == "well" and not _mira.is_walking())
	_world.studies.going.clear()
	_world.studies.begin(_mira, [_question("far_store", "quarry_1")], _world)
	assert_eq(Messages.activity_text(_mira, _world), "thinking by the well", "not watching it")
	_step_until(func() -> bool: return _mira.place == "quarry_1" and not _mira.is_walking())
	assert_eq(Messages.activity_text(_mira, _world), "watching the quarry closely")


func test_the_card_and_a_thought_have_it() -> void:
	_step_until(func() -> bool: return _mira.job == "scholar")
	_world.studies.going.clear()
	var card: Dictionary = _card(_mira)["study"]
	assert_eq(card.keys(), ["bent"], "also between two questions")
	_world.studies.begin(_mira, [_question("spoiling", "food_store")], _world)
	card = _card(_mira)["study"]
	assert_eq(card["question"], "Why does the food rot?")
	assert_eq([card["step"], card["tried"]], ["look", 0])
	assert_does_not_have(_card(_world.entities["tom"]), "study")


func test_their_bent_makes_such_questions_likelier() -> void:
	var bent: String = _world.studies.bent_of(_mira, _world)
	var mine: String = Studies.BENTS[bent][-1]  # not food
	var other: String = Studies.BENTS["stars" if bent != "stars" else "sick"][0]
	var count := 0
	for i in 400:
		_world._tick += 1
		_world.studies.begin(_mira, [_question(other, ""), _question(mine, "")], _world)
		count += int(_world.studies.going["mira"]["kind"] == mine)
	assert_between(count, 260, 340, "three times as often, so about 300 of 400")


func test_a_question_does_not_come_back_right_away() -> void:
	var questions := []
	for kind: String in ["tools", "water", "dark", "beauty"]:
		questions.append(_question(kind, ""))
	questions[0]["share"] = 1000.0
	var kinds := []
	for i in 8:
		_world._tick += 1
		_world.studies.begin(_mira, questions, _world)
		kinds.append(_world.studies.going["mira"]["kind"])
		_world.studies.done(_mira)
	assert_eq(kinds.count("tools"), 2, "every fourth time, however pressing it is")


func test_hunger_and_cold_count_three_times() -> void:
	_world.studies._bents["mira"] = "stars"  # so that it's about neither
	for kind: String in ["food", "cold"]:
		var count := 0
		for i in 400:
			_world._tick += 1
			_world.studies.begin(_mira, [_question("beauty", ""), _question(kind, "")], _world)
			count += int(_world.studies.going["mira"]["kind"] == kind)
		assert_between(count, 260, 340, "%s about 300 times of 400" % kind)


func test_the_bent_stays_when_the_parents_change() -> void:
	_step_until(func() -> bool: return "mira" in _world.studies._bents)
	var bent: String = _world.studies.bent_of(_mira, _world)
	for trade: String in ["farmer", "builder", "healer"]:
		_mira.trade = trade
		assert_eq(_world.studies.bent_of(_mira, _world), bent)
	assert_ne(Studies._find_bent(_mira, _world), "", "it would be another one now")


func test_with_a_full_board_what_works_waits_for_room() -> void:
	_world.studies._rules["try_works"] = 1.0
	_world.entities["food_store"].stock["wood"] = 100
	for title: String in ["a windmill", "a bridge", "a school", "a harp"]:
		_world.requests.post_idea(_mira, title, "Nobody has %s." % title, _world)
	assert_true(_world.requests.is_full())
	_think_of_a_bell()
	_step_until(func() -> bool: return _world.studies.going["mira"].get("waits", false))
	assert_null(_world.studies.teller(_world), "they've shown it already")
	assert_eq(_world.studies.describe(_mira, _world)["step"], "tell")
	_world.requests.board.clear()
	_step_until(func() -> bool: return not _world.requests.board.is_empty())
	assert_eq(_world.requests.board[0]["title"], "a bell")
	assert_false(_world.studies.is_at(_mira, Studies.TELL))


func test_every_kind_has_a_question_and_a_bent() -> void:
	var with_bent := []
	for kinds: Array in Studies.BENTS.values():
		with_bent.append_array(kinds)
	with_bent.sort()
	var asked: Array = Studies.QUESTIONS.keys()
	asked.sort()
	assert_eq(with_bent, asked)


func _answer(idea: Variant) -> void:
	var request: Dictionary = _ideas()[-1]
	var body := {"re": request["request_id"], "villager_id": "mira", "status": "ok"}
	body.merge({"idea": idea, "reason": "I looked at it."})
	_brain.received.emit(_world, "action_response", body)


## Until she has thought of a bell, for a question that has nothing to do with a place.
func _think_of_a_bell() -> void:
	_step_until(func() -> bool: return _mira.job == "scholar")
	_world.studies.going.clear()
	_world.studies.begin(_mira, [_question("evenings", "")], _world)
	_step_until(func() -> bool: return not _ideas().is_empty())
	_answer({"title": "a bell", "reason": "Nobody hears me.", "builds_on": "well"})


func test_what_works_is_shown_by_the_well_and_only_then_asked_for() -> void:
	_world.studies._rules["try_works"] = 1.0
	_world.entities["food_store"].stock["wood"] = 100
	_think_of_a_bell()
	assert_true(_world.studies.is_at(_mira, Studies.TRY))
	assert_eq(_world.requests.board, [], "not before it was tried")
	_step_until(func() -> bool: return _world.studies.is_trying(_mira))
	assert_eq(_world.studies.going["mira"]["with"], "wood")
	_step_until(func() -> bool: return _world.studies.is_at(_mira, Studies.TELL))
	assert_eq(_world.studies.teller(_world), _mira)
	_step_until(func() -> bool: return not _world.studies.is_at(_mira, Studies.TELL))
	var ideas: Array = _world.requests.board.filter(
		func(one: Dictionary) -> bool: return one["title"] == "a bell"
	)
	assert_eq(ideas.size(), 1)
	assert_eq(ideas[0]["reason"], "Nobody hears me. I tried it with wood, and it works.")
	var told := "\n".join(_world.chronicle.lines_since(-1, 200))
	assert_string_contains(told, "what works: a bell")


func test_what_fails_is_thought_about_again_and_given_up_after_three_tries() -> void:
	_world.studies._rules["try_works"] = -1.0
	_world.entities["food_store"].stock["wood"] = 200
	_think_of_a_bell()
	for i in 3:
		var asked := _ideas().size()
		if i < 2:
			_step_until(func() -> bool: return _ideas().size() > asked)
			var tried: Array = _ideas()[-1]["idea"]["tried"]
			assert_eq(tried.size(), i + 1)
			assert_eq(tried[0], "Tried a bell with wood, and it didn't work")
			var message := {"v": 1, "id": "s-1", "tick": 1, "type": "thought_request"}
			var sent: String = JSON.stringify(message.merged({"body": _ideas()[-1]}))
			assert_eq(MessageSchemas.new().check(JSON.parse_string(sent)), "")
			assert_eq(_world.studies.describe(_mira, _world)["tried"], i + 1)
			_answer({"title": "a bell", "reason": "Nobody hears me.", "builds_on": "well"})
	_step_until(func() -> bool: return _world.studies.going.get("mira", {}).get("tried", 0) == 0)
	assert_eq(
		_world.requests.board.filter(func(o: Dictionary) -> bool: return o["title"] == "a bell"), []
	)


func test_without_plenty_of_anything_they_wait() -> void:
	_think_of_a_bell()
	for item: String in ["wood", "fibre"]:
		_world.entities["food_store"].stock.erase(item)
	assert_eq(_world.studies._use_some(_world), "")
	_world.entities["food_store"].stock["fibre"] = 9
	assert_eq(_world.studies._use_some(_world), "", "9 isn't plenty for 2")
	_world.entities["food_store"].stock["fibre"] = 10
	assert_eq(_world.studies._use_some(_world), "fibre")
	assert_eq(_world.entities["food_store"].stock["fibre"], 8)


func test_nothing_comes_to_mind() -> void:
	_step_until(func() -> bool: return not _ideas().is_empty())
	_answer(null)
	assert_false(_world.studies.has_one(_mira))


func test_the_question_is_gone_with_another_job_and_is_saved_until_then() -> void:
	_step_until(func() -> bool: return _world.studies.has_one(_mira))
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_world.studies.save_state()))
	var copy := Studies.new(Content.load_object("config", "world"))
	copy.load_state(saved)
	assert_eq(copy.going, _world.studies.going)
	_mira.job = "farmer"
	_mira.has_fixed_job = true
	_step_until(func() -> bool: return not _world.studies.has_one(_mira))
	assert_eq(_world.studies.describe(_mira, _world), {})
