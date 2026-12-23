extends GutTest
## The link to the brain, against a tiny WebSocket server that plays the brain.

const BrainLink := preload("res://brain_link.gd")
const Content := preload("res://content.gd")
const Dialer := preload("res://dialer.gd")
const Main := preload("res://main.gd")
const MessageSchemas := preload("res://message_schemas.gd")
const NewWorld := preload("res://new_world.gd")
const World := preload("res://world.gd")

const DIR := "user://gut_brain_link"
const PLAN := {"re": "cmd-1", "summary": "2 builders", "orders": []}


class FakeBrain:
	extends RefCounted
	var got: Array[Dictionary] = []
	var peer: WebSocketPeer  # the latest sim to connect
	var connections := 0
	var refuses := false
	var _listener := TCPServer.new()

	func listen(port := 0) -> int:
		_listener.listen(port, "127.0.0.1")
		return _listener.get_local_port()

	func die() -> void:
		_listener.stop()
		if peer != null:
			peer.close(-1)
		peer = null

	func poll() -> void:
		if _listener.is_listening() and _listener.is_connection_available():
			peer = WebSocketPeer.new()
			peer.accept_stream(_listener.take_connection())
			connections += 1
		if peer == null:
			return
		peer.poll()
		if peer.get_ready_state() != WebSocketPeer.STATE_OPEN:
			return
		while peer.get_available_packet_count() > 0:
			got.append(JSON.parse_string(peer.get_packet().get_string_from_utf8()))
		if refuses:
			peer.close(1008, "another sim is already connected")

	func say(type: String, body: Dictionary, version := 1) -> void:
		var message := {"v": version, "type": type, "id": "brain-1", "tick": 0, "body": body}
		peer.send_text(JSON.stringify(message))


var _brain: FakeBrain
var _link: BrainLink
var _world: World
var _received: Array
var _saved_max_fps: int


func before_each() -> void:
	_saved_max_fps = Engine.max_fps
	_received = []
	_brain = FakeBrain.new()
	_link = BrainLink.new()
	_link.received.connect(
		func(_w: World, type: String, body: Dictionary) -> void: _received.append([type, body])
	)
	_world = NewWorld.create(Content.load_object("config", "world"))


func after_each() -> void:
	Engine.max_fps = _saved_max_fps
	_link.stop()
	_brain.die()
	for folder: String in [DIR.path_join("a"), DIR.path_join("b"), DIR]:
		if DirAccess.dir_exists_absolute(folder):
			for file in DirAccess.get_files_at(folder):
				DirAccess.remove_absolute(folder.path_join(file))
			DirAccess.remove_absolute(folder)


func _url(port: int) -> String:
	return "ws://127.0.0.1:%d/v1/sim" % port


## Lets both ends talk until the condition holds, with no time passing for the
## link's own timers. Fails the test after 5 seconds.
func _until(condition: Callable, what: String) -> bool:
	var deadline := Time.get_ticks_msec() + 5000
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			fail_test("never happened: %s" % what)
			return false
		_brain.poll()
		_link.poll(0.0, _world)
		OS.delay_msec(1)
	return true


func _has_hellos(count: int) -> Callable:
	return func() -> bool: return _brain.got.size() == count


func test_says_hello_with_a_valid_message() -> void:
	for i in 7:
		_world.step()
	_link.start(_url(_brain.listen()))
	await get_tree().process_frame
	if not _until(_has_hellos(1), "hello"):
		return
	var hello := _brain.got[0]
	assert_eq(MessageSchemas.new().check(hello), "")
	assert_eq(hello["type"], "hello")
	assert_eq(int(hello["tick"]), 7)
	assert_eq(hello["body"]["world_id"], _world.world_id)


func test_retries_every_5_seconds_and_finds_a_brain_that_comes_back() -> void:
	var port := _brain.listen()
	_link.start(_url(port))
	if not _until(_has_hellos(1), "first hello"):
		return
	_brain.die()
	if not _until(func() -> bool: return not _link.is_open(), "noticing the brain died"):
		return
	assert_eq(_brain.listen(port), port)
	_link.poll(Dialer.RETRY_SECONDS - 0.1, _world)
	for i in 50:
		_brain.poll()
		_link.poll(0.0, _world)
		OS.delay_msec(1)
	assert_eq(_brain.connections, 1, "not before 5 seconds")
	_link.poll(0.2, _world)
	_until(_has_hellos(2), "second hello")


func test_starts_without_a_brain_and_finds_it_later() -> void:
	var port := _brain.listen()
	_brain.die()
	_link.start(_url(port))
	_link.poll(0.0, _world)
	var is_waiting := func() -> bool: return _link._dialer._peer == null
	if not _until(is_waiting, "giving up the first time"):
		return
	_brain.listen(port)
	_link.poll(Dialer.RETRY_SECONDS, _world)
	assert_true(_until(_has_hellos(1), "hello"))


func test_invalid_messages_are_ignored_and_the_link_stays() -> void:
	_link.start(_url(_brain.listen()))
	if not _until(_has_hellos(1), "hello"):
		return
	_brain.peer.send_text("not JSON")
	_brain.peer.send_text("[1]")
	_brain.say("command_plan", {"re": "cmd-1"})
	_brain.say("no_such_type", {})
	_brain.say("hello", {"world_id": "w", "sim_version": "1"})
	_brain.say("command_plan", PLAN)
	_until(func() -> bool: return not _received.is_empty(), "the good one")
	assert_eq(_received, [["command_plan", PLAN]])
	assert_true(_link.is_open())
	assert_eq(_brain.connections, 1)


func test_the_words_so_far_in_a_talk_get_through() -> void:
	_link.start(_url(_brain.listen()))
	if not _until(_has_hellos(1), "hello"):
		return
	var part := {"re": "tr-1", "villager_id": "mira", "so_far": "The well"}
	_brain.say("chat_part", part)
	_until(func() -> bool: return not _received.is_empty(), "the words")
	assert_eq(_received, [["chat_part", part]])


## So that the next new message can't be forgotten here (#641).
func test_every_message_has_a_direction() -> void:
	var from_sim := ["command_confirm", "god_command", "hello", "memory_event", "mind_request"]
	from_sim.append_array(["request_post", "thought_request"])
	var folder: String = BrainLink.MessageSchemas.default_dir()
	var all := []
	for file in DirAccess.get_files_at(folder):
		if file.get_slice(".", 0) not in ["common", "envelope"]:
			all.append(file.get_slice(".", 0))
	var known := from_sim + BrainLink.FROM_BRAIN
	known.sort()
	all.sort()
	assert_eq(known, all)


func test_hangs_up_on_another_contract_version() -> void:
	_link.start(_url(_brain.listen()))
	if not _until(_has_hellos(1), "hello"):
		return
	_brain.say("command_plan", PLAN, 2)
	_until(func() -> bool: return not _link.is_open(), "hanging up")
	assert_eq(_received, [])


func test_a_brain_that_turns_the_sim_away_is_logged_once() -> void:
	_brain.refuses = true
	_link.start(_url(_brain.listen()))
	for i in 3:
		var before := _brain.connections
		_link.poll(Dialer.RETRY_SECONDS, _world)
		_until(func() -> bool: return _brain.connections > before, "a try")
		_until(func() -> bool: return _link._dialer._peer == null, "being refused")
		assert_string_contains(_link._last_log, "another sim is already connected")


func test_addresses() -> void:
	assert_true(BrainLink.is_url(Main.DEFAULT_BRAIN_URL))
	for bad: String in ["", "ws://", "localhost:8765", "http://a", "ws://a b"]:
		assert_false(BrainLink.is_url(bad), bad)


func _state(world: World) -> Dictionary:
	var all := {"tick": world.tick}
	for id in world.entities:
		all[id] = world.entities[id].save_state()
	return all


## Lets the brain connect, and say something good and something bad, without any
## game time passing.
func _talk(main: Main) -> void:
	for i in 4:
		_brain.poll()
		main._process(0.0)
		OS.delay_msec(1)
	if _brain.peer != null and _brain.peer.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_brain.say("command_plan", PLAN)
		_brain.say("command_plan", {})


## Two servers from the same save: one alone, one with a brain that keeps
## coming, going and talking. Compared after every tick, at every speed.
func test_the_world_is_the_same_with_or_without_a_brain() -> void:
	var start := NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(start), "")
	var port := _brain.listen()
	var mains: Array[Main] = []
	for folder: String in ["a", "b"]:
		var dir := DIR.path_join(folder)
		DirAccess.make_dir_recursive_absolute(dir)
		assert_true(Main.SaveStore.new(dir).write(start))
		var main: Main = add_child_autofree(Main.new())
		main._client_port = "0"
		if folder == "b":
			main._brain_url = _url(port)
		main._start_server(dir)
		main.set_process(false)
		mains.append(main)
	var heard: Array = []
	mains[1]._brain.received.connect(
		func(_w: World, type: String, _body: Dictionary) -> void: heard.append(type)
	)

	for speed: String in ["idle", "normal", "fast"]:
		var seconds: float = mains[0]._config["seconds_per_tick"][speed]
		var connections_before := _brain.connections
		heard.clear()
		for i in 240:
			if i % 60 == 0:
				_brain.die()
			elif i % 60 == 20:
				_brain.listen(port)
			for main: Main in mains:
				main._speed.mode = speed
				main._clock.set_seconds_per_tick(seconds)
				# Its own speed, or it would go idle: no client is connected.
				main._client_server._speed = Main.Speed.new(main._config["seconds_per_tick"])
				main._process(seconds)
			_talk(mains[1])
			if _state(mains[0]._world) != _state(mains[1]._world):
				fail_test("different at tick %d, %s speed" % [mains[0]._world.tick, speed])
				return
		assert_gt(_brain.connections, connections_before + 2, "came and went at %s" % speed)
		assert_gt(heard.size(), 50, "talked at %s" % speed)
	assert_eq(mains[0]._world.tick, 3 * 240)
	mains[1]._brain.stop()
