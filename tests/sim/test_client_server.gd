extends GutTest
## The client server, talked to by real WebSocket clients in this process.
## tests/sim/client.sh checks real output against the contract's schemas.

const ClientServer := preload("res://client_server.gd")
const Content := preload("res://content.gd")
const Dialer := preload("res://dialer.gd")
const Entity := preload("res://entity.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Speed := preload("res://speed.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const HELLO := {"client_version": "test"}

## What comes in between, and has tests of its own.
const OTHERS := ["history", "news", "families", "techs", "happenings", "ground", "wilds"]

var _server: ClientServer
var _world: World
var _speed: Speed


func before_each() -> void:
	_speed = Speed.new({"idle": 15, "normal": 5, "fast": 0.8})
	_world = _new_world()
	_server = _listen(1000.0)


func _new_world() -> World:
	var world := NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(world), "")
	return world


func _listen(rate: float) -> ClientServer:
	var server := ClientServer.new(rate, _speed)
	assert_eq(server.listen(0), OK)
	return server


func _connect(path := ClientServer.PATH) -> WebSocketPeer:
	var client := WebSocketPeer.new()
	client.inbound_buffer_size = Dialer.INBOUND_BUFFER_BYTES  # as the app
	assert_eq(client.connect_to_url("ws://127.0.0.1:%d%s" % [_server.port(), path]), OK)
	_pump(client, func() -> bool: return client.get_ready_state() == WebSocketPeer.STATE_OPEN)
	return client


## Runs both ends until `done` returns true, for at most 2 seconds.
func _pump(client: WebSocketPeer, done: Callable) -> bool:
	for i in 2000:
		_server.poll(_world)
		client.poll()
		if done.call():
			return true
		OS.delay_msec(1)
	return false


func _send(client: WebSocketPeer, type: String, body: Dictionary, changes := {}) -> void:
	var message := {"v": 1, "type": type, "id": "client-1", "tick": 0, "body": body}
	message.merge(changes, true)
	client.send_text(JSON.stringify(message))


## The next message, without the history, the news, the families and the techs: test_news.gd,
## test_families.gd and test_techs.gd have those.
func _receive(client: WebSocketPeer) -> Dictionary:
	while true:
		if not _pump(client, func() -> bool: return client.get_available_packet_count() > 0):
			return {}
		var message: Dictionary = JSON.parse_string(client.get_packet().get_string_from_utf8())
		if message["type"] not in OTHERS:
			return message
	return {}


func _greet(client: WebSocketPeer) -> Array:
	_send(client, "hello", HELLO)
	return [_receive(client), _receive(client), _receive(client)]


## Whether nothing arrives during a short wait.
func _stays_quiet(client: WebSocketPeer) -> bool:
	for i in 50:
		_server.poll(_world)
		client.poll()
		OS.delay_msec(1)
	return client.get_available_packet_count() == 0


func _states(world: World) -> Dictionary:
	var states := {}
	for id in world.entities:
		states[id] = world.entities[id].save_state()
	return states


func test_hello_gets_welcome_then_the_static_world_then_a_snapshot() -> void:
	var client := _connect()
	assert_true(_stays_quiet(client), "nothing before hello")
	var messages := _greet(client)
	assert_eq(
		messages.map(func(m: Dictionary) -> String: return m["type"]),
		["welcome", "world_static", "snapshot"]
	)
	assert_eq(messages[0]["body"]["world_id"], _world.world_id)
	var real := _world.entities_of("place").filter(
		func(place: Entity) -> bool: return place.wild.is_empty()  # the others are only names (#727)
	)
	assert_eq(messages[1]["body"]["places"].size(), real.size())
	assert_eq(messages[2]["body"]["villagers"].size(), 8)
	var ids := {}
	for message: Dictionary in messages:
		ids[message["id"]] = true
	assert_eq(ids.size(), 3, "every id is different")


func test_one_snapshot_per_tick_and_the_static_world_only_when_it_changes() -> void:
	var client := _connect()
	_greet(client)
	assert_true(_stays_quiet(client), "no tick, no snapshot")
	_world.step()
	var message := _receive(client)
	assert_eq([message["type"], int(message["tick"])], ["snapshot", 1])
	assert_true(_stays_quiet(client))

	_world.entities.erase("tom")
	_world.step()
	assert_eq(_receive(client)["type"], "world_static")
	assert_eq(_receive(client)["body"]["villagers"].size(), 7)


func test_snapshots_are_capped_and_the_newest_one_wins() -> void:
	_server = _listen(5.0)  # at most one every 200 ms
	var client := _connect()
	_greet(client)
	var start := Time.get_ticks_msec()
	for i in 10:
		_world.step()
		_server.poll(_world)
	var message := _receive(client)
	assert_eq(int(message["tick"]), 10, "ticks 1 to 9 are skipped")
	assert_gt(Time.get_ticks_msec() - start, 150)


func test_inspect_answers_with_the_villager_or_not_found() -> void:
	var client := _connect()
	_greet(client)
	_send(client, "inspect", {"villager_id": "ana"}, {"id": "client-7"})
	var body: Dictionary = _receive(client)["body"]
	assert_eq([body["re"], body["found"]], ["client-7", true])
	assert_eq(body["villager"]["name"], "Ana Reed")
	assert_eq(body["villager"]["place"], "reed_house")
	_send(client, "inspect", {"villager_id": "nobody"}, {"id": "client-8"})
	assert_eq(_receive(client)["body"], {"re": "client-8", "found": false})


func test_build_here_puts_a_crane_on_the_quarry() -> void:
	_world.techs.known["masonry"] = 0
	var client := _connect()
	_greet(client)
	for is_done: bool in [true, false]:
		_send(client, "build_here", {"building": "quarry_crane", "place": "quarry_1"})
		var answer := _receive(client)
		while not answer.is_empty() and answer["type"] != "build_result":
			answer = _receive(client)
		assert_eq(answer["body"]["done"], is_done, answer["body"]["text"])
	assert_has(_world.entities, "quarry_crane_1")


func test_messages_that_break_the_contract_disconnect_only_that_client() -> void:
	var good := _connect()
	_greet(good)
	var hello := {"v": 1, "type": "hello", "id": "c", "tick": 0, "body": HELLO}
	var broken := {
		"not json": "hi",
		"not an object": "[]",
		"before hello": hello.merged({"type": "inspect", "body": {"villager_id": "ana"}}, true),
		"unknown type": hello.merged({"type": "command"}, true),
		"extra field": hello.merged({"extra": 1}),
		"bad tick": hello.merged({"tick": -1}, true),
		"bad id": hello.merged({"id": "no spaces"}, true),
		"empty version": hello.merged({"body": {"client_version": ""}}, true),
		"no version": hello.merged({"body": {}}, true),
		"unknown kind": hello.merged({"body": HELLO.merged({"kind": "tv"})}, true),
		"last seen before time": hello.merged({"body": HELLO.merged({"last_seen_tick": -1})}, true),
		"last seen isn't a tick":
		hello.merged({"body": HELLO.merged({"last_seen_tick": 1.5})}, true),
		"extra in the body": hello.merged({"body": HELLO.merged({"color": "red"})}, true),
	}
	for case: String in broken:
		var bad := _connect()
		var text: String = broken[case] if broken[case] is String else JSON.stringify(broken[case])
		bad.send_text(text)
		var closed := func() -> bool: return bad.get_ready_state() == WebSocketPeer.STATE_CLOSED
		assert_true(_pump(bad, closed), "%s is disconnected" % case)
		assert_eq(bad.get_close_code(), 1008, case)
	_pump(good, func() -> bool: return _server.client_count() == 1)
	assert_eq(_server.client_count(), 1)
	_world.step()
	assert_eq(_receive(good)["type"], "snapshot", "the good client carries on")


func test_an_old_client_that_answers_a_proposal_is_disconnected() -> void:
	var client := _connect()
	_greet(client)
	_send(client, "proposal_answer", {"proposal_id": "request-1", "approve": true})
	_pump(client, func() -> bool: return client.get_ready_state() == WebSocketPeer.STATE_CLOSED)
	assert_eq(client.get_close_code(), 1008)
	assert_eq(client.get_close_reason(), "unknown message type")


func test_the_panel_is_welcome_too() -> void:
	for kind: String in ["pc", "panel"]:
		var client := _connect()
		_send(client, "hello", HELLO.merged({"kind": kind}))
		assert_eq(_receive(client).get("type"), "welcome", kind)


func test_an_old_client_is_told_to_update() -> void:
	var client := _connect()
	_send(client, "hello", HELLO, {"v": 2})
	_pump(client, func() -> bool: return client.get_ready_state() == WebSocketPeer.STATE_CLOSED)
	assert_string_contains(client.get_close_reason(), "update your client")


func test_wrong_address_is_refused() -> void:
	var client := _connect("/elsewhere")
	_send(client, "hello", HELLO)
	assert_true(
		_pump(client, func() -> bool: return client.get_ready_state() == WebSocketPeer.STATE_CLOSED)
	)


func test_clients_never_change_the_world() -> void:
	var alone := _new_world()
	var staying := _connect()
	_greet(staying)
	for i in 1500:
		alone.step()
		_world.step()
		if i % 300 == 0:
			var visitor := _connect()
			_greet(visitor)
			_send(visitor, "inspect", {"villager_id": "tom"})
			_receive(visitor)
			visitor.close()
		_server.poll(_world)
		staying.poll()
	assert_eq(_world.tick, alone.tick)
	assert_eq_deep(_states(_world), _states(alone))


func _walk_there(villager: Villager) -> void:
	while villager.is_walking():
		villager.step(_world)


func test_activity_text() -> void:
	var tom: Villager = _world.entities["tom"]
	assert_eq(Messages.activity_text(tom, _world), "idle")
	tom.activity = "sleep"
	assert_eq(Messages.activity_text(tom, _world), "sleeping")
	tom.walk_to("food_store", _world)
	assert_eq(Messages.activity_text(tom, _world), "walking to the food store")
	tom.walk_to("well", _world)
	assert_eq(Messages.activity_text(tom, _world), "walking to the well")
	tom.walk_to("holt_house", _world)
	assert_eq(Messages.activity_text(tom, _world), "walking home")
	tom.activity = "wander"
	assert_eq(Messages.activity_text(tom, _world), "wandering home")
	tom.walk_to("well", _world)
	assert_eq(Messages.activity_text(tom, _world), "wandering to the well")
	_walk_there(tom)
	assert_eq(Messages.activity_text(tom, _world), "at the well")
	tom.walk_to("holt_house", _world)
	_walk_there(tom)
	assert_eq(Messages.activity_text(tom, _world), "at home")
	var ana: Villager = _world.entities["ana"]
	ana.start_talking(tom, 10)
	assert_eq(Messages.activity_text(ana, _world), "talking to Tom Holt")


func test_a_watcher_does_not_keep_the_world_awake() -> void:
	var watcher := _connect()
	_send(watcher, "hello", {"client_version": "test", "kind": "watcher", "last_seen_tick": 0})
	assert_eq(_receive(watcher)["type"], "welcome")
	assert_eq(_speed.mode, "idle", "a watcher connecting doesn't wake it")
	var pc := _connect()
	_greet(pc)
	assert_eq(_speed.mode, "normal")
	pc.close()
	_pump(pc, func() -> bool: return _server.client_count() == 1)
	assert_eq(_speed.mode, "idle", "only a watcher is left")


func test_techs_come_once_and_again_when_they_change() -> void:
	var client := _connect()
	_send(client, "hello", {"client_version": "0.1.0"})
	assert_eq(_next_techs(client)["known"], [])
	_world.techs.known["pottery"] = 0
	_world.step()
	var techs := _next_techs(client)
	assert_eq(techs["known"][0]["id"], "pottery")
	assert_true(techs["learnable"].any(func(t: Dictionary) -> bool: return t["id"] == "kiln"))


func _next_techs(client: WebSocketPeer) -> Dictionary:
	while _pump(client, func() -> bool: return client.get_available_packet_count() > 0):
		var message: Dictionary = JSON.parse_string(client.get_packet().get_string_from_utf8())
		if message["type"] == "techs":
			return message["body"]
	return {}
