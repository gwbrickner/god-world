extends GutTest
## Commands from a client, through the sim to a pretend brain and back.

const BrainLink := preload("res://brain_link.gd")
const ClientServer := preload("res://client_server.gd")
const Commands := preload("res://commands.gd")
const Connection := preload("res://client/connection.gd")
const Content := preload("res://content.gd")
const MessageSchemas := preload("res://message_schemas.gd")
const NewWorld := preload("res://new_world.gd")
const Speed := preload("res://speed.gd")
const Thoughts := preload("res://thoughts.gd")
const World := preload("res://world.gd")

const TO_ALL := {"text": "everyone go to the well", "scope": {"all": true}}
const ORDER := {"scope": {"all": true}, "action": "go_to", "target": "well"}

var _world: World
var _server: ClientServer
var _link: BrainLink
var _commands: Commands
var _schemas: MessageSchemas
var _brain_listener: TCPServer
var _brain: WebSocketPeer  # the pretend brain's end
var _brain_got: Array
var _clients: Array[Connection]
var _statuses: Array  # per client, the bodies of its command_status messages


func before_each() -> void:
	_world = NewWorld.create(Content.load_object("config", "world"))
	_world.self_build.is_on = false
	assert_eq(NewWorld.populate(_world), "")
	_server = ClientServer.new(1000.0, Speed.new({"idle": 15, "normal": 5, "fast": 0.8}))
	assert_eq(_server.listen(0), OK)
	_link = BrainLink.new()
	_commands = Commands.new(_server, _link)
	_schemas = MessageSchemas.new()
	_brain = null
	_brain_got = []
	_brain_listener = TCPServer.new()
	assert_eq(_brain_listener.listen(0, "127.0.0.1"), OK)
	_clients = []
	_statuses = []


func after_each() -> void:
	_link.stop()
	for client in _clients:
		client.close()


func _pump() -> void:
	_server.poll(_world)
	_link.poll(0.0, _world)
	if _brain_listener.is_connection_available():
		_brain = WebSocketPeer.new()
		_brain.accept_stream(_brain_listener.take_connection())
	if _brain != null:
		_brain.poll()
		while _brain.get_available_packet_count() > 0:
			var message: Dictionary = JSON.parse_string(_brain.get_packet().get_string_from_utf8())
			assert_eq(_schemas.check(message), "", "to the brain")
			if message["type"] != "hello":
				_brain_got.append(message)
	for client in _clients:
		client.poll(0.0)
	OS.delay_msec(1)


func _until(condition: Callable, what: String) -> bool:
	var deadline := Time.get_ticks_msec() + 5000
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			fail_test("never happened: %s" % what)
			return false
		_pump()
	return true


func _connect_brain() -> void:
	_link.start("ws://127.0.0.1:%d/v1/sim" % _brain_listener.get_local_port())
	_until(func() -> bool: return _link.is_open(), "the brain connecting")


func _add_client() -> Connection:
	var client := Connection.new()
	var got := []
	_statuses.append(got)
	_clients.append(client)
	client.received.connect(
		func(type: String, body: Dictionary, _tick: int) -> void:
			if type == "command_status":
				got.append(body)
	)
	client.open("127.0.0.1:%d" % _server.port())
	var count := _clients.size()
	_until(func() -> bool: return _server._watching_count() == count, "a client connecting")
	return client


func _brain_says(type: String, body: Dictionary) -> void:
	var message := {"v": 1, "type": type, "id": "brain-1", "tick": 0, "body": body}
	var text := JSON.stringify(message)
	assert_eq(_schemas.check(JSON.parse_string(text)), "", "from the brain")
	_brain.send_text(text)


## Waits until every client has heard `count` statuses, and returns the last one.
func _status(count: int) -> Dictionary:
	var has_all := func() -> bool:
		return _statuses.all(func(got: Array) -> bool: return got.size() >= count)
	if not _until(has_all, "status number %d" % count):
		return {}
	for got: Array in _statuses:
		assert_eq(got, _statuses[0], "every client hears the same")
		assert_eq(got.size(), count)
	return _statuses[0][-1]


func _wait_for_brain(count: int) -> Dictionary:
	if not _until(func() -> bool: return _brain_got.size() >= count, "a message to the brain"):
		return {}
	return _brain_got[-1]


## Gives a command and has the brain plan it. Returns the command's id.
func _plan(summary := "All 8 villagers walk to the well") -> String:
	_clients[0].send("command", TO_ALL)
	var id: String = _wait_for_brain(1)["body"]["command_id"]
	_status(1)
	_brain_says("command_plan", {"re": id, "summary": summary, "orders": [ORDER]})
	_status(2)
	return id


func test_a_command_goes_to_the_brain_with_what_it_needs() -> void:
	_connect_brain()
	_add_client()
	_add_client()
	var sent_id := _clients[1].send(
		"command", {"text": "Ana, go home", "scope": {"villagers": ["ana"]}}
	)
	var command := _wait_for_brain(1)
	assert_eq(command["type"], "god_command")
	var body: Dictionary = command["body"]
	assert_eq(_status(1), {"re": sent_id, "command_id": body["command_id"], "status": "thinking"})
	assert_eq(body["text"], "Ana, go home")
	assert_eq(body["source"], "pc")
	assert_eq(body["scope"], {"villagers": ["ana"]})
	assert_eq(body["villagers"].size(), 8)
	assert_has(
		body["villagers"],
		{"id": "ana", "name": _world.entities["ana"].name, "family": _world.entities["ana"].family}
	)
	var menu := {}
	for entry: Dictionary in body["menu"]:
		menu[entry["id"]] = entry.get("targets", [])
	assert_eq(
		menu.keys(),
		[
			"allow_self_building",
			"any_work",
			"build",
			"carry_on",
			"forbid_match",
			"gather",
			"go_home",
			"go_to",
			"work_as"
		]
	)
	assert_has(menu["work_as"], {"id": "builder", "label": "builder"})
	assert_eq(menu["go_home"], [])
	assert_eq(menu["go_to"].size(), _world.entities_of("place").size())
	assert_has(menu["go_to"], {"id": "well", "label": _world.entities["well"].label})


func test_a_plan_is_shown_and_confirming_it_reaches_the_brain() -> void:
	_connect_brain()
	_add_client()
	_add_client()
	var id := _plan()
	assert_eq(_statuses[1][1]["status"], "planned")
	assert_eq(_statuses[1][1]["summary"], "All 8 villagers walk to the well")
	_clients[1].send("command_confirm", {"command_id": id, "confirmed": true})
	var confirm := _wait_for_brain(2)
	assert_eq(confirm["type"], "command_confirm")
	assert_eq(confirm["body"], {"command_id": id, "confirmed": true})


func test_cancelling_tells_the_brain_and_everyone() -> void:
	_connect_brain()
	_add_client()
	var id := _plan()
	_clients[0].send("command_confirm", {"command_id": id, "confirmed": false})
	assert_eq(_wait_for_brain(2)["body"], {"command_id": id, "confirmed": false})
	assert_eq(_status(3)["status"], "cancelled")


func test_a_plan_without_orders_failed_and_says_why() -> void:
	_connect_brain()
	_add_client()
	_clients[0].send("command", TO_ALL)
	var id: String = _wait_for_brain(1)["body"]["command_id"]
	_brain_says("command_plan", {"re": id, "summary": "Nobody here can fly", "orders": []})
	var status := _status(2)
	assert_eq(status["status"], "failed")
	assert_eq(status["detail"], "Nobody here can fly")


func test_the_brain_can_still_give_up_after_the_confirm() -> void:
	_connect_brain()
	_add_client()
	var id := _plan()
	_clients[0].send("command_confirm", {"command_id": id, "confirmed": true})
	_wait_for_brain(2)
	_brain_says("command_plan", {"re": id, "summary": "That plan is too old", "orders": []})
	var status := _status(3)
	assert_eq(status["status"], "failed")
	assert_eq(status["detail"], "That plan is too old")


func test_without_a_brain_a_command_fails_at_once() -> void:
	_add_client()
	_clients[0].send("command", TO_ALL)
	var status := _status(1)
	assert_eq(status["status"], "failed")
	assert_eq(status["detail"], "the brain isn't connected")


func test_losing_the_brain_fails_every_open_command() -> void:
	_connect_brain()
	_add_client()
	_plan()
	_brain.close(-1)
	var status := _status(3)
	assert_eq(status["status"], "failed")
	assert_eq(status["detail"], "the brain disconnected")
	assert_eq(_commands._open.size(), 0)


func test_unknown_ids_and_answers_out_of_turn_are_ignored() -> void:
	_connect_brain()
	_add_client()
	_brain_says("command_plan", {"re": "cmd-9", "summary": "Hm", "orders": [ORDER]})
	_clients[0].send("command_confirm", {"command_id": "cmd-9", "confirmed": true})
	var id := _plan()
	_brain_says("command_plan", {"re": id, "summary": "A second plan", "orders": [ORDER]})
	for i in 50:
		_pump()
	assert_eq(_statuses[0].size(), 2, "only thinking and planned")
	assert_eq(_brain_got.size(), 1, "only the command")
	assert_true(_link.is_open())
	assert_true(_clients[0].is_open())


func test_messages_that_break_the_contract_disconnect_the_client() -> void:
	var bad := {
		"command":
		[
			{"text": "", "scope": {"all": true}},
			{"text": "x".repeat(501), "scope": {"all": true}},
			{"text": 5, "scope": {"all": true}},
			{"text": "go", "scope": {"all": false}},
			{"text": "go", "scope": {"villagers": []}},
			{"text": "go", "scope": {"villagers": ["ana", "ana"]}},
			{"text": "go", "scope": {"villagers": [1]}},
			{"text": "go", "scope": "all"},
			{"text": "go"},
		],
		"command_confirm":
		[
			{"command_id": "cmd-1"},
			{"command_id": "a b", "confirmed": true},
			{"command_id": "cmd-1", "confirmed": 1},
		],
		"request_answer":
		[
			{"request_id": "request-1"},
			{"request_id": "a b", "answer": "yes"},
			{"request_id": "request-1", "answer": "maybe"},
			{"request_id": "request-1", "answer": true},
		],
	}
	for type: String in bad:
		for body: Dictionary in bad[type]:
			_clients.clear()
			_statuses.clear()
			_until(func() -> bool: return _server.client_count() == 0, "an empty server")
			var client := _add_client()
			client.send(type, body)
			_until(func() -> bool: return not client.is_open(), "a disconnect for %s" % body)
			assert_eq(client.close_reason, "bad %s" % type)
			client.close()


func _confirmed_plan() -> String:
	_connect_brain()
	_add_client()
	var id := _plan()
	_clients[0].send("command_confirm", {"command_id": id, "confirmed": true})
	_wait_for_brain(2)
	return id


func test_confirmed_orders_and_powers_are_carried_out() -> void:
	var id := _confirmed_plan()
	assert_eq(_world.powers.gifts, [])
	var gift := {"power": "gift_wood", "target": "well", "count": 30}
	var heal := {"power": "heal", "target": "tom"}
	var said := {"command_id": id, "orders": [ORDER], "powers": [gift, heal]}
	_brain_says("god_orders", said)
	var status := _status(3)
	assert_eq([status["command_id"], status["status"]], [id, "carried_out"])
	assert_eq(status["detail"], "Not everything worked: Tom is well already.")
	for villager in _world.entities_of("villager"):
		assert_eq(villager.order["id"], "go_to")
	assert_eq(_world.powers.gifts.size(), 1)
	assert_eq(_commands._open.size(), 0)


func test_a_bad_order_is_dropped_and_the_rest_still_run() -> void:
	var id := _confirmed_plan()
	var bad := ORDER.merged({"target": "moon"}, true)
	var good := {"scope": {"villagers": ["ana"]}, "action": "go_to", "target": "well"}
	_brain_says("god_orders", {"command_id": id, "orders": [bad, good]})
	var status := _status(3)
	assert_eq(status["status"], "carried_out")
	assert_eq(status["detail"], "Not everything worked: go_to needs a place to go to")
	assert_eq(_world.entities["ana"].order["target"], "well")
	assert_eq(_world.entities["tom"].order, {})


func test_only_bad_orders_fail_the_command() -> void:
	var id := _confirmed_plan()
	var bad := ORDER.merged({"target": "moon"}, true)
	_brain_says("god_orders", {"command_id": id, "orders": [bad]})
	assert_eq(_status(3)["status"], "failed")


func test_orders_nobody_confirmed_are_ignored() -> void:
	_connect_brain()
	_add_client()
	var id := _plan()
	_brain_says("god_orders", {"command_id": id, "orders": [ORDER]})
	_brain_says("god_orders", {"command_id": "cmd-9", "orders": [ORDER]})
	for i in 50:
		_pump()
	assert_eq(_statuses[0].size(), 2)
	for villager in _world.entities_of("villager"):
		assert_eq(villager.order, {})


func test_a_client_that_joins_late_can_answer_the_plan() -> void:
	_connect_brain()
	_add_client()
	var id := _plan()
	_add_client()
	_until(func() -> bool: return _statuses[1].size() == 1, "the plan for the second client")
	assert_eq(_statuses[1][0], _statuses[0][1])
	_clients[1].send("command_confirm", {"command_id": id, "confirmed": true})
	assert_true(_wait_for_brain(2)["body"]["confirmed"])
	_add_client()
	for i in 50:
		_pump()
	assert_eq(_statuses[2], [], "it's answered, so there's nothing to show")


func test_the_first_answer_wins() -> void:
	_connect_brain()
	_add_client()
	_add_client()
	var id := _plan()
	_clients[0].send("command_confirm", {"command_id": id, "confirmed": true})
	_wait_for_brain(2)
	_clients[1].send("command_confirm", {"command_id": id, "confirmed": false})
	for i in 50:
		_pump()
	assert_eq(_brain_got.size(), 2, "the brain hears one answer")
	_brain_says("god_orders", {"command_id": id, "orders": [ORDER]})
	assert_eq(_status(3)["status"], "carried_out")


## Hands out ORDER while these villagers are eating, so that they think first.
func _hand_out_to_eaters(ids: Array) -> String:
	_commands._orders.thoughts = Thoughts.new(_link, Content.load_object("config", "world"))
	var id := _confirmed_plan()
	for villager_id: String in ids:
		_world.entities[villager_id].activity = "eat"
	_brain_says("god_orders", {"command_id": id, "orders": [ORDER]})
	_wait_for_brain(2 + ids.size())
	return id


func _answer(villager_id: String, response: String) -> void:
	for message: Dictionary in _brain_got:
		var body: Dictionary = message["body"]
		if message["type"] == "thought_request" and body["villager"]["id"] == villager_id:
			var answer := {"re": body["request_id"], "villager_id": villager_id, "status": "ok"}
			answer.merge({"action": "go_to", "target": "well", "reason": "Because."})
			_brain_says("action_response", answer.merged({"response": response}))


func test_carried_out_waits_and_says_who_pushed_back() -> void:
	var id := _hand_out_to_eaters(["ana", "mira", "oskar", "tom"])
	assert_eq(_status(3)["status"], "thinking", "nobody can answer the plan anymore")
	_answer("tom", "refuse")
	_answer("ana", "comply_grudgingly")
	_answer("oskar", "comply")
	for i in 50:
		_pump()
	assert_eq(_statuses[0].size(), 3, "Mira is still thinking")
	_brain_says("command_plan", {"re": id, "summary": "Too old", "orders": []})
	_answer("mira", "comply_grudgingly")
	var status := _status(4)
	assert_eq(status["status"], "carried_out")
	assert_eq(status["summary"], "All 8 villagers walk to the well")
	assert_eq(status["detail"], "Tom refused. Ana and Mira went grudgingly.")
	assert_eq(_commands._open.size(), 0)


func test_nothing_to_tell_when_everyone_complies() -> void:
	_hand_out_to_eaters(["ana", "tom"])
	_answer("ana", "comply")
	_answer("tom", "comply")
	var status := _status(4)
	assert_eq(status["status"], "carried_out")
	assert_does_not_have(status, "detail")


func test_losing_the_brain_while_they_think_still_carries_it_out() -> void:
	_hand_out_to_eaters(["tom"])
	_status(3)
	_brain.close()
	assert_eq(_status(4)["status"], "carried_out")
	assert_eq(_world.entities["tom"].order["id"], "go_to")
