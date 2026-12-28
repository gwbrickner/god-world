extends "board_test.gd"
## The daily news and the history (decision 0040), and what clients get of them.

const Chronicle := preload("res://chronicle.gd")
const ClientMessages := preload("res://client_messages.gd")
const ClientServer := preload("res://client_server.gd")
const Dialer := preload("res://dialer.gd")
const MessageSchemas := preload("res://message_schemas.gd")
const News := preload("res://news.gd")

const TEXT := "Mira and Tom got married by the well, and everyone came."

## Midnight is 18 hours after the world began.
const MIDNIGHT := 1080

var _news: News
var _server: ClientServer


func before_each() -> void:
	super()
	_listeners.clear()  # their request ids are the same
	_news = News.new(_world, Thoughts.new(_brain, Content.load_object("config", "world")))


func _asked() -> Array:
	return (
		_brain
		. got
		. filter(func(m: Dictionary) -> bool: return m["type"] == "thought_request")
		. map(func(m: Dictionary) -> Dictionary: return m["body"])
		. filter(func(b: Dictionary) -> bool: return b["trigger"]["kind"] == "news")
	)


func _run_to(tick: int) -> void:
	while _world.tick < tick:
		_world.step()


func _answer(text: String) -> void:
	var body := {"re": _asked()[-1]["request_id"], "status": "failed" if text.is_empty() else "ok"}
	if not text.is_empty():
		body["news"] = text
	_brain.received.emit(_world, "action_response", body)


func test_the_news_is_asked_for_at_midnight() -> void:
	_world.chronicle.add(5, "Ana and Tom talked: the rain")
	_run_to(MIDNIGHT - 1)
	assert_eq(_asked(), [])
	_world.step()
	assert_eq(_asked().size(), 1)
	var request: Dictionary = _asked()[0]
	assert_eq(request["trigger"], {"kind": "news"})
	assert_does_not_have(request, "villager")
	assert_eq(request["news"]["date_text"], "spring day 1, year 1")
	assert_has(request["news"]["lines"], "Ana and Tom talked: the rain")
	var message := {"v": 1, "type": "thought_request", "id": "sim-1", "tick": 1, "body": request}
	assert_eq(MessageSchemas.new().check(JSON.parse_string(JSON.stringify(message))), "")


func test_the_answer_belongs_to_the_day_before() -> void:
	_world.chronicle.add(5, "Ana and Tom talked: the rain")
	_run_to(MIDNIGHT)
	_world.step()
	_answer(TEXT)
	assert_eq(_world.chronicle.news, [{"tick": MIDNIGHT - 1, "text": TEXT}] as Array[Dictionary])
	assert_has(_world.chronicle.lines_since(-1, 40), TEXT)
	assert_does_not_have(_world.chronicle.lines_between(MIDNIGHT, MIDNIGHT + DAY, 40), TEXT)


func test_without_an_answer_there_is_no_news() -> void:
	_world.chronicle.add(5, "Ana and Tom talked: the rain")
	_run_to(MIDNIGHT)
	_answer("")
	assert_eq(_world.chronicle.news, [] as Array[Dictionary])


func test_a_day_on_which_nothing_happened_costs_no_thought() -> void:
	_world.chronicle.load_rows([])
	_news._on_midnight(_world)
	assert_eq(_asked(), [])


func test_what_matters_stays_when_there_is_too_much() -> void:
	var chronicle := Chronicle.new()
	chronicle.keep(1, Chronicle.BIRTH, "Pip Holt was born")
	for i in 9:
		chronicle.add(2 + i, "talk %d" % i)
	assert_eq(chronicle.lines_between(0, 100, 3), ["Pip Holt was born", "talk 7", "talk 8"])
	assert_eq(chronicle.lines_between(2, 4, 3), ["talk 0", "talk 1"])


func test_long_news_is_cut_after_a_word_in_the_recent_lines() -> void:
	var chronicle := Chronicle.new()
	chronicle.add_news(1, "wonder ".repeat(30).strip_edges())
	var line: String = chronicle.lines_since(0, 1)[0]
	assert_lt(line.length(), Chronicle.MAX_LINE + 1)
	assert_string_ends_with(line, " wonder…")
	assert_eq(chronicle.news[0]["text"].length(), 209, "all of it")


func test_the_history_is_never_forgotten() -> void:
	var chronicle := Chronicle.new()
	for i in 2 * Chronicle.MAX_ENTRIES:
		chronicle.keep(i, Chronicle.WEDDING, "wedding %d" % i, ["a", "b"])
	assert_eq(chronicle.history.size(), 2 * Chronicle.MAX_ENTRIES)
	assert_eq(chronicle.save_rows().size(), Chronicle.MAX_ENTRIES)
	assert_eq(
		chronicle.history[0],
		{"tick": 0, "kind": "wedding", "text": "wedding 0", "villager_ids": ["a", "b"]}
	)


func _open_client() -> WebSocketPeer:
	_server = ClientServer.new(1000.0, Speed.new({"idle": 15, "normal": 5, "fast": 0.8}))
	assert_eq(_server.listen(0), OK)
	var client := WebSocketPeer.new()
	client.inbound_buffer_size = Dialer.INBOUND_BUFFER_BYTES  # as the app
	assert_eq(client.connect_to_url("ws://127.0.0.1:%d/v1/client" % _server.port()), OK)
	for i in 2000:
		_server.poll(_world)
		client.poll()
		if client.get_ready_state() == WebSocketPeer.STATE_OPEN:
			break
		OS.delay_msec(1)
	var body := {"client_version": "test"}
	client.send_text(
		JSON.stringify({"v": 1, "type": "hello", "id": "c-1", "tick": 0, "body": body})
	)
	return client


## The entries of each history and news message that comes now, as [type, texts].
func _messages_to(client: WebSocketPeer) -> Array:
	var found := []
	for i in 60:
		_server.poll(_world)
		client.poll()
		while client.get_available_packet_count() > 0:
			var message: Dictionary = JSON.parse_string(client.get_packet().get_string_from_utf8())
			if message["type"] in ["history", "news"]:
				var texts: Array = message["body"]["entries"].map(
					func(entry: Dictionary) -> String: return entry["text"]
				)
				found.append([message["type"], texts])
		OS.delay_msec(1)
	return found


func test_a_client_gets_everything_once_and_then_what_is_new() -> void:
	_run_to(9 * DAY)
	_world.chronicle.history.clear()
	_world.chronicle.keep(5, Chronicle.WEDDING, "Mira and Tom got married")
	_world.chronicle.add_news(1 * DAY, "too long ago")
	_world.chronicle.add_news(8 * DAY, "yesterday")
	var client := _open_client()
	var first := _messages_to(client)
	assert_eq(first, [["history", ["Mira and Tom got married"]], ["news", ["yesterday"]]])
	_world.chronicle.keep(_world.tick, Chronicle.BIRTH, "Pip Holt was born")
	_world.chronicle.add_news(_world.tick - 1, "today")
	_world._tick += 1
	assert_eq(_messages_to(client), [["history", ["Pip Holt was born"]], ["news", ["today"]]])
	_world._tick += 1
	assert_eq(_messages_to(client), [])


func test_a_long_history_comes_in_parts_the_newest_first() -> void:
	_world.chronicle.history.clear()
	for i in 1100:
		_world.chronicle.keep(i, Chronicle.BIRTH, "birth %d" % i)
	var client := _open_client()
	var parts := []
	for i in 4:
		_world.step()
		for one: Array in _messages_to(client):
			if one[0] == "history":
				parts.append([one[1].size(), one[1][0]])
	assert_eq(parts, [[500, "birth 600"], [500, "birth 100"], [100, "birth 0"]])


func test_a_client_hears_of_an_empty_history_too() -> void:
	_world.chronicle.history.clear()
	assert_eq(_messages_to(_open_client()), [["history", []], ["news", []]])


func test_the_entries_have_their_date() -> void:
	_world.chronicle.history.clear()
	_world.chronicle.keep(1441, Chronicle.BIRTH, "Pip Holt was born", ["pip"])
	var expected := {
		"tick": 1441,
		"date": "spring day 2, year 1",
		"kind": "birth",
		"text": "Pip Holt was born",
		"villager_ids": ["pip"],
	}
	assert_eq_deep(ClientMessages.history(_world, 0, 99)["entries"], [expected])


## Whoever connects at noon can read what the morning brought (#646).
func test_today_can_be_read_today() -> void:
	_run_to(MIDNIGHT + 60)
	_world.chronicle.load_rows([])
	_world.chronicle.add(_world.tick - 61, "yesterday")
	_world.chronicle.add(_world.tick - 60, "at midnight")
	var client := _open_client()
	assert_eq(_today_to(client), [["at midnight"]])
	assert_eq(_today_to(client), [], "only when there's something new")
	_world._tick += 1
	_world.chronicle.add(_world.tick, "just now")
	assert_eq(_today_to(client), [["at midnight", "just now"]])
	_world._tick = MIDNIGHT + DAY
	assert_eq(_today_to(client), [[]], "a new day")


func _today_to(client: WebSocketPeer) -> Array:
	var found := []
	for i in 60:
		_server.poll(_world)
		client.poll()
		while client.get_available_packet_count() > 0:
			var message: Dictionary = JSON.parse_string(client.get_packet().get_string_from_utf8())
			if message["type"] == "news":
				found.append(
					message["body"]["today"].map(
						func(one: Dictionary) -> String: return one["text"]
					)
				)
		OS.delay_msec(1)
	return found
