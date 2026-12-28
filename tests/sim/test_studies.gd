extends "board_test.gd"
## A scholar's question that lasts for days (#733): they watch, and then they think.

const Ideas := preload("res://ideas.gd")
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
	assert_false(_world.studies.has_one(_mira), "then a new question can come")


func test_they_stand_where_the_trouble_is() -> void:
	_step_until(func() -> bool: return _mira.task.get("id") == "think")
	_world.studies.going.clear()
	_world.studies.begin(_mira, [_question("far_store", "quarry_1")], _world)
	_mira.task = {}
	_step_until(func() -> bool: return _mira.place == "quarry_1" and not _mira.is_walking())
	assert_eq(Messages.activity_text(_mira, _world), "watching the quarry closely")
	_world.studies.going["mira"]["step"] = Studies.THINK
	assert_eq(Messages.activity_text(_mira, _world), "thinking by the quarry")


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


func test_with_a_full_board_one_still_sees_them_at_work() -> void:
	var names := ["a windmill", "a bridge", "a school", "a harp", "a kite", "a sundial"]
	for title: String in names:
		_world.requests.post_idea(_mira, title, "Nobody has %s." % title, _world)
	assert_true(_world.requests.is_full())
	var kinds := {}
	_step_until(
		func() -> bool:
			if _world.studies.has_one(_mira):
				kinds[_world.studies.going["mira"]["kind"]] = true
			return kinds.size() == 2
	)
	assert_eq(_ideas(), [], "no thought is spent on what has no room")


func test_every_kind_has_a_question_and_a_bent() -> void:
	var with_bent := []
	for kinds: Array in Studies.BENTS.values():
		with_bent.append_array(kinds)
	with_bent.sort()
	var asked: Array = Studies.QUESTIONS.keys()
	asked.sort()
	assert_eq(with_bent, asked)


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
