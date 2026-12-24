extends "board_test.gd"
## A scholar thinks about what the village could learn next (#439).

const Ideas := preload("res://ideas.gd")
const MessageSchemas := preload("res://message_schemas.gd")
const Techs := preload("res://techs.gd")


func before_each() -> void:
	super()
	_listeners.clear()  # only one can hand out request ids
	var config := Content.load_object("config", "world")
	_listeners.append(Ideas.new(_world, Thoughts.new(_brain, config)))


func _requests() -> Array:
	return (
		_brain
		. got
		. filter(func(m: Dictionary) -> bool: return m["type"] == "thought_request")
		. map(func(m: Dictionary) -> Dictionary: return m["body"])
		. filter(func(b: Dictionary) -> bool: return b["trigger"]["kind"] == "idea")
	)


func _give(request: Dictionary, idea: Variant) -> void:
	var body := {"re": request["request_id"], "villager_id": request["villager"]["id"]}
	body.merge({"status": "ok", "idea": idea, "reason": "I looked at the hill."})
	_brain.received.emit(_world, "action_response", body)


func _message(body: Dictionary) -> Dictionary:
	var message := {"v": 1, "type": "thought_request", "id": "sim-1", "tick": 1, "body": body}
	return JSON.parse_string(JSON.stringify(message))


## The village learns on, however long its god takes to answer (#439).
func test_with_a_full_board_they_think_about_learning() -> void:
	for title: String in ["A boat", "A tall lookout", "A bell"]:
		_post_idea("ana", title)
	assert_true(_world.requests.is_full())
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


func test_the_news_has_the_first_idea_about_each_and_then_one_in_some_days() -> void:
	var lines := func() -> int:
		return (
			_world
			. chronicle
			. lines_since(-1, 200)
			. filter(func(line: String) -> bool: return "could lead to" in line)
			. size()
		)
	var mira := _villager("mira")
	var think := func(id: String) -> void: Ideas._think_ahead(mira, id, "something", _world)
	think.call("carpentry")
	think.call("carpentry")
	assert_eq(lines.call(), 1)
	think.call("pottery")
	assert_eq(lines.call(), 2, "the first about this one")
	_world._tick += 4 * DAY
	think.call("carpentry")
	assert_eq(lines.call(), 2)
	_world._tick += DAY
	think.call("carpentry")
	assert_eq(lines.call(), 3)
	assert_gte(_world.techs.progress["carpentry"], 480.0, "the points always count")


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
