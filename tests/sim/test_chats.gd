extends "board_test.gd"
## The god talks with one villager (#332).

const Chats := preload("res://chats.gd")
const ClientServer := preload("res://client_server.gd")
const Commands := preload("res://commands.gd")
const MessageSchemas := preload("res://message_schemas.gd")


## Keeps what clients would get.
class PretendServer:
	extends ClientServer
	var sent: Array[Dictionary] = []

	func broadcast(type: String, body: Dictionary) -> void:
		sent.append({"type": type, "body": body})

	func send(_client: Client, type: String, body: Dictionary) -> void:
		sent.append({"type": type, "body": body})


var _config: Dictionary
var _server: PretendServer
var _commands: Commands
var _chats: Chats
var _asked := 0


func before_each() -> void:
	super()
	_config = Content.load_object("config", "world")
	_server = PretendServer.new(10.0, Speed.new({"idle": 15, "normal": 5, "fast": 0.8}))
	_listeners.remove_at(0)  # only one can hand out request ids
	var thoughts := Thoughts.new(_brain, _config)
	_commands = Commands.new(_server, _brain, thoughts)
	_chats = Chats.new(_world, _server, _brain, thoughts, _commands, _config)
	_brain.got.clear()


func _do(what: String, text := "", id := "mira") -> void:
	var body := {"villager_id": id, "do": what}
	if not text.is_empty():
		body["text"] = text
	_server.chatted.emit(_world, null, body)


func _answer(chat: Dictionary, status := "ok") -> void:
	var asked := _asked_for()
	var body := {"re": asked["request_id"], "villager_id": asked["villager"]["id"]}
	body.merge({"status": status, "chat": chat} if status == "ok" else {"status": status})
	_brain.received.emit(_world, "action_response", body)


func _says(text: String, asks := false) -> void:
	_answer({"says": text, "asks": asks})


## The newest chat request, checked against its schema.
func _asked_for() -> Dictionary:
	var found := _of_type(_brain.got, "thought_request")
	_asked = found.size()
	return found[-1] if not found.is_empty() else {}


func _of_type(messages: Array, type: String) -> Array:
	return (
		messages
		. filter(func(m: Dictionary) -> bool: return m["type"] == type)
		. map(func(m: Dictionary) -> Dictionary: return m["body"])
	)


func _state() -> Dictionary:
	return _of_type(_server.sent, "chat_state")[-1]


func _texts() -> Array:
	return _state()["lines"].map(
		func(line: Dictionary) -> String: return "%s: %s" % [line["from"], line["text"]]
	)


func test_a_talk_from_hello_to_what_they_remember() -> void:
	_do("start")
	assert_eq(_state(), {"villager_id": "mira", "lines": [], "is_thinking": false})
	_do("say", "Good morning, Mira.\nHow are you?")
	assert_true(_state()["is_thinking"])
	var asked := _asked_for()
	assert_eq(asked["trigger"], {"kind": "chat"})
	assert_does_not_have(asked, "menu")
	assert_eq(
		asked["chat"], {"lines": [{"from": "god", "text": "Good morning, Mira. How are you?"}]}
	)
	_says("I'm well.")
	assert_false(_state()["is_thinking"])
	assert_eq(_texts(), ["god: Good morning, Mira. How are you?", "villager: I'm well."])
	_do("end")
	assert_true("ended" in _state())
	assert_eq(_asked_for()["chat"]["ended"], true)
	_answer({"about": "how the night was", "tone": "warm"})
	var told: Dictionary = _of_type(_brain.got, "memory_event")[-1]
	assert_string_contains(told["text"], "The god talked with Mira")
	assert_string_contains(told["text"], ": how the night was")
	assert_eq(told["villager_ids"], ["mira"])
	assert_eq(_chats.villager_id, "")


func test_kind_words_help_a_little_and_harsh_ones_hurt_once_a_day() -> void:
	var mira := _villager("mira")
	mira.set_trust(0.5)
	assert_almost_eq(_trust_after("neutral"), 0.5, 0.0001)
	assert_almost_eq(_trust_after("warm"), 0.51, 0.0001)
	assert_almost_eq(_trust_after("warm"), 0.51, 0.0001, "nobody is talked into loyalty")
	assert_almost_eq(_trust_after("tense"), 0.51, 0.0001)
	assert_eq(mira.save_state()["talked_day"], mira.talked_day)
	_world._tick += DAY
	assert_almost_eq(_trust_after("tense"), 0.5, 0.0001)


func _trust_after(tone: String) -> float:
	_do("start")
	_do("say", "Hello.")
	_says("Hello yourself.")
	_do("end")
	_answer({"about": "the weather", "tone": tone})
	return _villager("mira").trust


func test_all_messages_fit_the_contract() -> void:
	var schemas := MessageSchemas.new()
	_do("start")
	_do("say", "Hello.")
	_says("Hello yourself.")
	_do("end")
	for message: Dictionary in _brain.got:
		var envelope := {"v": 1, "type": message["type"], "id": "sim-1", "tick": 1}
		envelope["body"] = message["body"]
		assert_eq(schemas.check(JSON.parse_string(JSON.stringify(envelope))), "", message["type"])


func test_they_stand_still_and_go_on_where_they_were() -> void:
	for is_light: bool in [false, true]:
		var worlds := [_world]
		_world.set_light(is_light)
		var mira := _villager("mira")
		mira.activity = "wander"
		mira.order = {"id": "go_to", "target": "quarry_1", "until_tick": 0}
		assert_true(mira.walk_to("quarry_1", worlds[0]))
		for i in 2:
			_world.step()
		_do("start")
		var before := mira.save_state()
		var at := mira.position
		for i in 5:
			_world.step()
		assert_eq(mira.position, at, "light: %s" % is_light)
		assert_eq(mira.save_state()["path"], before["path"])
		assert_eq(Messages.activity_text(mira, _world), "talking with the god")
		_do("end")
		for i in 200:
			_world.step()
			if mira.order.is_empty():
				break
		assert_eq(mira.place, "quarry_1", "the order still counts")
		mira.order = {}
		mira.walk_to("well", _world)
		for i in 60:
			_world.step()


func test_being_woken_up_costs_sleep_and_they_go_back_to_it() -> void:
	var mira := _villager("mira")
	_world._tick = 2 * 1440 - 60 - 6 * 60  # at night
	mira.position = _world.spots_at(mira.house)[0]
	mira.place = mira.house
	for i in 30:
		_world.step()
	assert_eq(mira.activity, "sleep")
	_do("start")
	assert_eq(_texts()[0], "note: The god woke Mira up.")
	_do("say", "Wake up!")
	assert_true(_asked_for()["chat"]["was_asleep"])
	var slept := mira.minutes_slept
	for i in 5:
		_world.step()
	assert_eq(mira.minutes_slept, slept)
	_do("end")
	for i in 5:
		_world.step()
	assert_eq(mira.minutes_slept, slept + 5)


func test_who_cannot_talk() -> void:
	_do("start", "", "nobody")
	assert_string_contains(_state()["ended"], "Nobody like that")
	_villager("elsie").age = 4.0
	_do("start", "", "elsie")
	assert_string_contains(_state()["ended"], "too small to talk")
	_villager("hanne").ill_until = _world.tick + 100
	_do("start", "", "hanne")
	assert_string_contains(_state()["ended"], "too weak")
	_do("start")
	_do("start", "", "tom")
	assert_eq(_state()["ended"], "You're talking with Mira Holt already.")
	assert_eq(_chats.villager_id, "mira", "and that goes on")
	assert_false(_villager("tom").is_listening)


func test_a_request_becomes_a_command_and_they_hear_when_he_takes_it_back() -> void:
	_do("start")
	_do("say", "Please go to the well.")
	_says("The well? If you say so.", true)
	assert_true(_state()["lines"][0]["asks"])
	var command: Dictionary = _of_type(_brain.got, "god_command")[-1]
	assert_eq(command["text"], "Please go to the well.")
	assert_eq(command["scope"], {"villagers": ["mira"]})
	assert_true(_villager("mira").order.is_empty(), "nothing happens before he says yes")
	var plan := {"re": command["command_id"], "summary": "Mira to the well"}
	plan["orders"] = [{"scope": command["scope"], "action": "go_to", "target": "well"}]
	_brain.received.emit(_world, "command_plan", plan)
	_server.command_confirmed.emit(command["command_id"], false)
	assert_eq(_texts()[-1], "note: %s" % Chats.TOOK_BACK)
	_do("say", "Never mind.")
	assert_has(_asked_for()["chat"]["lines"], {"from": "note", "text": Chats.TOOK_BACK})


func test_a_request_taken_back_after_the_talk_tells_nobody() -> void:
	_do("start")
	_do("say", "Please go to the well.")
	_says("If I must.", true)
	var command: Dictionary = _of_type(_brain.got, "god_command")[-1]
	var plan := {"re": command["command_id"], "summary": "Mira to the well"}
	plan["orders"] = [{"scope": command["scope"], "action": "go_to", "target": "well"}]
	_brain.received.emit(_world, "command_plan", plan)
	_do("end")
	var before := _of_type(_server.sent, "chat_state").size()
	_server.command_confirmed.emit(command["command_id"], false)
	assert_eq(_of_type(_server.sent, "chat_state").size(), before)


func test_the_line_they_answered_becomes_the_command_and_not_a_newer_one() -> void:
	_do("start")
	_do("say", "Please go to the well.")
	_do("say", "It's a lovely day.")
	_says("I'd rather not.", true)
	var command: Dictionary = _of_type(_brain.got, "god_command")[-1]
	assert_eq(command["text"], "Please go to the well.")
	assert_true(_state()["lines"][0].get("asks", false))
	assert_does_not_have(_state()["lines"][1], "asks")
	_says("It is.")
	assert_eq(_of_type(_brain.got, "god_command").size(), 1)
	_do("say", "Go to the quarry then.")
	_says("Fine.", true)
	var ids: Array = _of_type(_server.sent, "command_status").map(
		func(status: Dictionary) -> String: return status["re"]
	)
	assert_ne(ids[0], ids[-1], "each has an id of its own")


func test_a_talk_about_a_letter_begins_with_it() -> void:
	var reason := {"who": "mira", "why": "worry", "about": "", "tick": 0}
	var text := "I worry about the winter, and so does Tom. ".repeat(9).strip_edges()
	assert_between(text.length(), 300, 400, "as long as letters are")
	_world.letters.write(reason, text, _world)
	for id: String in ["tom", "mira"]:
		_server.chatted.emit(
			_world, null, {"villager_id": id, "do": "start", "letter_id": "letter-1"}
		)
		var expected := [] if id == "tom" else ["villager: %s" % text]
		assert_eq(_texts(), expected, "it's Mira's letter")
		_do("end", "", id)


func test_they_know_who_lives_here() -> void:
	_do("start")
	_do("say", "Who do you like most?")
	var others: Array = _asked_for()["others"]
	var names: Array = others.map(func(one: Dictionary) -> String: return one["id"])
	assert_eq(names.size(), 7, "everybody else")
	var family: Array = names.slice(0, 2)
	family.sort()
	assert_eq(family, ["elsie", "tom"], "the family first")
	for one: Dictionary in others:
		assert_has(one, "age")
	_world.entities["tom"].trade = "fisher"
	_do("say", "And who catches the fish?")
	_answer({"says": "Tom does.", "asks": false})
	others = _asked_for()["others"]
	var tom := others.filter(func(one: Dictionary) -> bool: return one["id"] == "tom")
	assert_eq(tom[0]["trade"], "fisher")


func test_reading_along() -> void:
	_do("start")
	_do("say", "Hello.")
	_brain.received.emit(_world, "chat_part", {"re": "x", "villager_id": "mira", "so_far": "I am"})
	assert_eq(_state()["so_far"], "I am")
	_says("I am fine.")
	assert_does_not_have(_state(), "so_far")


func test_what_he_says_meanwhile_is_answered_next() -> void:
	_do("start")
	_do("say", "Hello.")
	_do("say", "Are you there?")
	assert_eq(_of_type(_brain.got, "thought_request").size(), 1)
	_says("Yes?")
	assert_eq(_of_type(_brain.got, "thought_request").size(), 2)
	assert_eq(_asked_for()["chat"]["lines"].size(), 3)


func test_no_answer_is_said_and_the_talk_goes_on() -> void:
	_do("start")
	_do("say", "Hello.")
	_answer({}, "failed")
	assert_eq(_texts()[-1], "note: %s" % Chats.NO_ANSWER)
	_do("end")
	_answer({}, "failed")
	var told: Dictionary = _of_type(_brain.got, "memory_event")[-1]
	assert_string_ends_with(told["text"].split(" at ")[0], "The god talked with Mira")


func test_something_urgent_or_a_long_silence_ends_it() -> void:
	_do("start")
	_world.need_got_urgent.emit(_world, _villager("mira"), {"id": "hunger", "label": "Hunger"})
	assert_eq(_state()["ended"], "Mira has to go now: their hunger is urgent.")
	assert_false(_villager("mira").is_listening)
	_do("start")
	_chats._last_line_msec -= 601 * 1000
	_chats.poll(_world)
	assert_string_contains(_state()["ended"], "You were quiet")


func test_a_late_answer_does_not_get_into_the_next_talk() -> void:
	_do("start")
	_do("say", "Hello.")
	var late := _asked_for()
	_do("end")
	_do("start", "", "tom")
	var body := {"re": late["request_id"], "villager_id": "mira", "status": "ok"}
	body["chat"] = {"says": "Yes?", "asks": false}
	_brain.received.emit(_world, "action_response", body)
	assert_eq(_state()["lines"], [])


func test_a_chat_is_not_in_a_save() -> void:
	var before := _villager("mira").save_state()
	_do("start")
	assert_eq(_villager("mira").save_state(), before)
