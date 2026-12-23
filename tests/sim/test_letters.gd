extends "board_test.gd"
## Villagers write to the god (#333).

const ClientServer := preload("res://client_server.gd")
const Letters := preload("res://letters.gd")
const MessageSchemas := preload("res://message_schemas.gd")
const Postman := preload("res://postman.gd")


class PretendServer:
	extends ClientServer
	var sent: Array[Dictionary] = []

	func broadcast(type: String, body: Dictionary) -> void:
		sent.append({"type": type, "body": body})

	func send(_client: Client, type: String, body: Dictionary) -> void:
		sent.append({"type": type, "body": body})


var _server: PretendServer
var _postman: Postman
var _letters: Letters


func before_each() -> void:
	super()
	var config := Content.load_object("config", "world")
	_listeners.remove_at(0)  # only one can hand out request ids
	_server = PretendServer.new(10.0, Speed.new({"idle": 15, "normal": 5, "fast": 0.8}))
	_postman = Postman.new(_world, _server, Thoughts.new(_brain, config), config)
	_letters = _world.letters
	_brain.got.clear()


func _tell(kind: String, text: String, who: Array) -> void:
	_world.happenings.tell(kind, text, who, _world)


func _asked() -> Array:
	return (
		_brain
		. got
		. filter(func(m: Dictionary) -> bool: return m["type"] == "thought_request")
		. map(func(m: Dictionary) -> Dictionary: return m["body"])
	)


func _evening() -> void:
	var minute: int = _world.calendar.minute_of_day(_world.tick)
	_world._tick += posmod(Postman.EVENING - minute, DAY)
	_world.minute_passed.emit(_world)


func _write(text: String) -> void:
	var asked: Dictionary = _asked()[-1]
	var body := {"re": asked["request_id"], "villager_id": asked["villager"]["id"]}
	_brain.received.emit(_world, "action_response", body.merged({"status": "ok", "letter": text}))


func test_somebody_he_healed_writes_in_the_evening() -> void:
	_tell("healed", "The god made Oskar well again", ["oskar"])
	assert_eq(_asked(), [])
	_evening()
	var asked: Dictionary = _asked()[0]
	assert_eq(asked["trigger"], {"kind": "letter"})
	assert_eq(asked["letter"], {"why": "thanks", "about": "The god made Oskar well again"})
	assert_does_not_have(asked, "menu")
	_write("I'm up again. Thank you.")
	var sent: Dictionary = _server.sent[-1]
	assert_eq(sent["type"], "letters")
	var letter: Dictionary = sent["body"]["entries"][0]
	assert_eq([letter["name"], letter["text"]], ["Oskar Fenn", "I'm up again. Thank you."])
	assert_false(letter["is_read"])


func test_all_messages_fit_the_contract() -> void:
	var schemas := MessageSchemas.new()
	_tell("healed", "The god made Oskar well again", ["oskar"])
	_evening()
	var message := {"v": 1, "type": "thought_request", "id": "sim-1", "tick": 1}
	message["body"] = _asked()[0]
	assert_eq(schemas.check(JSON.parse_string(JSON.stringify(message))), "")


func test_the_strongest_reason_wins_and_nobody_writes_twice_in_a_row() -> void:
	_letters.was_hurt(_villager("tom"), "Lightning struck right next to Tom", _world)
	_tell("wedding", "Mira and Tom got married", ["mira", "tom"])
	assert_eq(_letters.pick(_world)["why"], "big")
	_letters.write(_letters.pick(_world), "We did it.", _world)
	assert_eq(_letters.pick(_world), {}, "not again before some days have passed")
	_tell("healed", "The god made Mira well again", ["mira"])
	_world._tick += 4 * DAY
	assert_eq(_letters.pick(_world)["who"], "tom", "Mira wrote the last one")


func test_a_reason_fades() -> void:
	_tell("healed", "The god made Oskar well again", ["oskar"])
	_world._tick += 5 * DAY - _world.calendar.minute_of_day(_world.tick)
	_letters.step(_world)
	assert_eq(_letters.pick(_world), {})


func test_a_worry_takes_some_days() -> void:
	var tom := _villager("tom")
	_world._tick += DAY - _world.calendar.minute_of_day(_world.tick)
	for day in 3:
		assert_eq(_letters.pick(_world), {})
		tom.set_need("hunger", 5.0)
		_letters.step(_world)
		_world._tick += DAY
	assert_eq(_letters.pick(_world)["about"], "Tom has been very hungry for 3 days now")


func test_a_midnight_with_somebody_who_has_no_needs_yet() -> void:
	_villager("elsie").needs.clear()
	_world._tick += DAY - _world.calendar.minute_of_day(_world.tick)
	_letters.step(_world)
	assert_eq(_letters.pick(_world), {})


func test_who_writes_when_somebody_dies_or_is_born() -> void:
	_world.deaths.die(_villager("tom"), "old_age", _world)
	assert_eq(_letters.pick(_world)["who"], "mira", "their partner")
	_tell("birth", "Elsie Holt was born to Mira and Tom", ["elsie"])
	assert_has(["mira", "tom"], _letters.pick(_world)["who"])


func test_a_small_child_does_not_write_and_a_gift_only_counts_in_need() -> void:
	_villager("elsie").age = 5.0
	_tell("healed", "The god made Elsie well again", ["elsie"])
	assert_eq(_letters.pick(_world), {})
	_world.powers.gifts.append({"id": "gift_1", "x": 5.0, "z": 5.0, "item": "food", "count": 9})
	_world.stores._change(_world.entities["food_store"].stock, "food", 500)
	_tell("god_gift", "The god left 9 food by the well", [])
	assert_eq(_letters.pick(_world), {}, "there's plenty")
	_world.entities["food_store"].stock.clear()
	_tell("god_gift", "The god left 9 food by the well", [])
	assert_string_ends_with(_letters.pick(_world)["about"], "when there was hardly any food left")


func test_no_words_means_the_reason_waits_for_tomorrow() -> void:
	_tell("healed", "The god made Oskar well again", ["oskar"])
	_evening()
	_brain.received.emit(
		_world, "action_response", {"re": _asked()[0]["request_id"], "status": "failed"}
	)
	assert_eq(_letters.kept, [])
	_world._tick += 60
	_evening()
	assert_eq(_asked().size(), 2)


func test_not_more_than_three_a_real_day() -> void:
	for i in 3:
		_postman._written_at.append(Time.get_unix_time_from_system())
	_tell("healed", "The god made Oskar well again", ["oskar"])
	_evening()
	assert_eq(_asked(), [])


func test_he_reads_it_and_writes_one_line_back() -> void:
	_letters.write({"who": "mira", "why": "thanks", "about": "", "tick": 0}, "Thank you.", _world)
	_server.letter_answered.emit(_world, {"id": "letter-1", "do": "read"})
	assert_true(_server.sent[-1]["body"]["entries"][0]["is_read"])
	var trust := _villager("mira").trust
	for text: String in ["You're\nwelcome.", "Something else."]:
		var body := {"id": "letter-1", "do": "answer", "text": text}
		_server.letter_answered.emit(_world, body)
	assert_eq(_letters.find("letter-1")["answer"], "You're welcome.", "only once")
	var told: Array = _brain.got.filter(
		func(m: Dictionary) -> bool: return m["type"] == "memory_event"
	)
	assert_eq(told[-1]["body"]["text"], "The god wrote back to Mira: You're welcome.")
	assert_eq(_villager("mira").trust, trust, "it moves nothing else")


func test_they_are_kept_in_a_save_and_only_the_newest() -> void:
	for i in 52:
		_letters.write({"who": "mira", "why": "big", "about": "", "tick": i}, "No. %d" % i, _world)
	assert_eq(_letters.kept.size(), 50)
	assert_eq(_letters.kept[0]["text"], "No. 2")
	_tell("healed", "The god made Oskar well again", ["oskar"])
	var before := _letters.save_state().duplicate(true)
	_letters.load_state(JSON.parse_string(JSON.stringify(before, "", true, true)))
	assert_eq_deep(_letters.save_state(), before)
