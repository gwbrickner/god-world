extends "board_test.gd"
## While you were away (decision 0036): what the chronicle keeps, and who gets a recap.

const Chronicle := preload("res://chronicle.gd")
const ClientServer := preload("res://client_server.gd")
const Dialer := preload("res://dialer.gd")
const MessageSchemas := preload("res://message_schemas.gd")
const Place := preload("res://place.gd")
const Recaps := preload("res://recaps.gd")

const TEXT := "While you were away a storehouse went up."

var _server: ClientServer
var _recaps: Recaps


func _listen() -> void:
	_listeners.clear()  # their request ids are the same as the recaps'
	_server = ClientServer.new(1000.0, Speed.new({"idle": 15, "normal": 5, "fast": 0.8}))
	assert_eq(_server.listen(0), OK)
	_recaps = Recaps.new(_server, Thoughts.new(_brain, Content.load_object("config", "world")))
	_brain.got.clear()


## Runs both ends for a moment, and returns the bodies of the recaps that came.
func _recaps_of(client: WebSocketPeer) -> Array:
	var bodies := []
	for i in 60:
		_server.poll(_world)
		client.poll()
		while client.get_available_packet_count() > 0:
			var message: Dictionary = JSON.parse_string(client.get_packet().get_string_from_utf8())
			if message["type"] == "recap":
				bodies.append(message["body"])
		OS.delay_msec(1)
	return bodies


## A new panel that says when it was last here, or doesn't if that's below 0.
func _open_panel(last_seen_tick: int) -> WebSocketPeer:
	var client := WebSocketPeer.new()
	client.inbound_buffer_size = Dialer.INBOUND_BUFFER_BYTES  # as the app
	assert_eq(client.connect_to_url("ws://127.0.0.1:%d/v1/client" % _server.port()), OK)
	for i in 2000:
		_server.poll(_world)
		client.poll()
		if client.get_ready_state() == WebSocketPeer.STATE_OPEN:
			break
		OS.delay_msec(1)
	var body := {"client_version": "test", "kind": "panel"}
	if last_seen_tick >= 0:
		body["last_seen_tick"] = last_seen_tick
	var hello := {"v": 1, "type": "hello", "id": "c-1", "tick": 0, "body": body}
	client.send_text(JSON.stringify(hello))
	assert_eq(_recaps_of(client), [])
	return client


func _asked() -> Array:
	return _brain.got.filter(func(m: Dictionary) -> bool: return m["type"] == "thought_request")


func _answer_recap(status := "ok") -> void:
	var body := {"re": _asked()[-1]["body"]["request_id"], "status": status}
	if status == "ok":
		body["recap"] = TEXT
	_brain.received.emit(_world, "action_response", body)


func _run_to(tick: int) -> void:
	while _world.tick < tick:
		_world.step()


func test_the_chronicle_keeps_the_newest_in_order() -> void:
	var chronicle := Chronicle.new()
	for tick: int in [10, 30, 20, 30]:
		chronicle.add(tick, "event %d" % chronicle.save_rows().size())
	var in_order := [[10, "event 0"], [20, "event 2"], [30, "event 1"], [30, "event 3"]]
	assert_eq(chronicle.save_rows(), in_order)
	assert_eq(chronicle.lines_since(10, 40), ["event 2", "event 1", "event 3"])
	assert_eq(chronicle.lines_since(10, 2), ["event 1", "event 3"], "the newest")
	assert_eq(chronicle.lines_since(30, 40), [])

	for i in Chronicle.MAX_ENTRIES:
		chronicle.add(100 + i, "x".repeat(300))
	assert_eq(chronicle.save_rows().size(), Chronicle.MAX_ENTRIES)
	assert_eq(chronicle.save_rows()[0], [100, "x".repeat(Chronicle.MAX_LINE)])


func test_what_goes_in_the_chronicle() -> void:
	var memories: Memories = _listeners[1]
	var talk := {"line": "Ana and Tom talked", "who": [_villager("ana")], "place": ""}
	talk["tick"] = 0
	memories.remember_talk(_world, talk, "")
	memories.remember_talk(_world, talk, "Ana told Tom about the rain")
	_ask("mira")
	_post_idea()
	_world.requests.answer("request-1", "yes", _world)
	_world.requests.answer("request-2", "build_it", _world)
	var made := {"world": _world.world_id, "request": "request-2", "made": ["windmill"]}
	made["line"] = "The windmill turns"
	_world.requests.close_made([made], _world)
	assert_eq(
		_world.chronicle.save_rows(),
		[
			[0, "Ana and Tom talked: Ana told Tom about the rain"],
			[1, "The god said yes to the storehouse"],
			[1, "The god will make a windmill to grind grain"],
			[1, "The windmill turns"],
		]
	)


func test_a_building_goes_in_when_its_done() -> void:
	var spot := Construction.find_site("storehouse", _world.entities["forest_1"], _world)
	Construction.begin("storehouse", spot, _world)
	for item: String in ["wood", "stone", "clay", "fibre"]:
		_stock(item, 500)
	_world.births._rules["max_villagers"] = 0  # a child on the way is news too
	_world.routine.work.hand_out_again(_world)
	while _world.tick < 5 * DAY and _world.chronicle.save_rows().is_empty():
		_world.step()
	assert_eq(_world.chronicle.save_rows().size(), 1)
	assert_eq(
		_world.chronicle.save_rows()[0][1], "The storehouse was finished", "there was a store"
	)


func test_the_first_of_a_kind_counts_what_was_there_from_the_start() -> void:
	var is_first := {"house": false, "storehouse": false, "workshop": true, "field": true}
	for building: String in is_first:
		var spot := Construction.find_site(building, null, _world)
		var site: Place = Construction.begin(building, spot, _world)
		assert_eq(Construction._is_first(site, _world), is_first[building], building)
		site.finish(Construction.kind(building)["place"])
		site = Construction.begin(building, Vector2(50, 50), _world)
		assert_false(Construction._is_first(site, _world), "a second %s" % building)


func test_who_was_away_gets_a_recap_and_nobody_else() -> void:
	_world.cold.is_on = false  # a house without firewood is news too
	_run_to(30)
	_world.chronicle.add(5, "too long ago")
	_world.chronicle.add(20, "The storehouse was finished")
	_run_to(400)
	_listen()
	var other := _open_panel(-1)
	assert_eq(_asked(), [])
	var client := _open_panel(10)
	assert_eq(_asked().size(), 1)
	var body: Dictionary = _asked()[0]["body"]
	assert_eq(body["trigger"], {"kind": "recap"})
	assert_eq(body["recap"]["since_tick"], 10)
	assert_eq(body["recap"]["since_text"], "spring day 1, year 1, 06:10")
	assert_eq(body["recap"]["lines"], ["The storehouse was finished"])
	assert_eq(body["recap"]["names"].size(), _world.entities_of("villager").size())
	assert_eq(body["recap"]["names"]["mira"], "Mira Holt")
	assert_does_not_have(body, "villager")
	assert_does_not_have(body, "menu")
	var message := {"v": 1, "type": "thought_request", "id": "sim-1", "tick": 100, "body": body}
	message = JSON.parse_string(JSON.stringify(message))
	assert_eq(MessageSchemas.new().check(message), "")

	_answer_recap()
	assert_eq(_recaps_of(client), [{"since_tick": 10.0, "text": TEXT}])
	assert_eq(_recaps_of(other), [])


func test_no_recap_after_a_short_break_or_from_the_future() -> void:
	_run_to(400)
	_listen()
	_open_panel(40)
	_open_panel(400)
	_open_panel(5000)
	assert_eq(_asked(), [])
	_open_panel(39)
	assert_eq(_asked().size(), 1)


func test_no_answer_means_no_recap() -> void:
	_run_to(400)
	_listen()
	var client := _open_panel(0)
	_answer_recap("failed")
	assert_eq(_recaps_of(client), [])
	client = _open_panel(0)
	assert_eq(_asked().size(), 2, "a failed one doesn't block the next")
	_brain.lost.emit()
	assert_eq(_recaps_of(client), [])
	client = _open_panel(0)
	assert_eq(_asked().size(), 3, "and neither does a dropped one")
	_answer_recap()
	assert_eq(_recaps_of(client).size(), 1)


func test_only_one_is_written_at_a_time() -> void:
	_run_to(400)
	_listen()
	var first := _open_panel(0)
	var second := _open_panel(0)
	assert_eq(_asked().size(), 1)
	_answer_recap()
	assert_eq(_recaps_of(first).size(), 1)
	assert_eq(_recaps_of(second), [])
	_open_panel(0)
	assert_eq(_asked().size(), 2)


func test_a_client_that_left_meanwhile_is_no_problem() -> void:
	_run_to(400)
	_listen()
	var client := _open_panel(0)
	client.close()
	for i in 200:
		_server.poll(_world)
		client.poll()
		OS.delay_msec(1)
	assert_eq(_server.client_count(), 0)
	_answer_recap()
	assert_eq(_server.client_count(), 0)


func test_without_a_brain_nothing_is_asked() -> void:
	_run_to(400)
	_listen()
	var config := Content.load_object("config", "world")
	_recaps = Recaps.new(_server, Thoughts.new(BrainLink.new(), config))
	var client := _open_panel(0)
	assert_eq([_asked(), _recaps_of(client)], [[], []])
