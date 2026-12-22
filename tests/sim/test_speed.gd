extends GutTest
## The world's three speeds (decision 0016) and who changes them.

const Calendar := preload("res://calendar.gd")
const ClientServer := preload("res://client_server.gd")
const Connection := preload("res://client/connection.gd")
const Content := preload("res://content.gd")
const Main := preload("res://main.gd")
const NewWorld := preload("res://new_world.gd")
const Speed := preload("res://speed.gd")
const TickClock := preload("res://tick_clock.gd")
const World := preload("res://world.gd")

const DIR := "user://gut_speed_saves"
const SECONDS := {"idle": 15, "normal": 5, "fast": 0.8}
const DAY := 1440
const SIX_IN_THE_MORNING := 360

var _world: World
var _speed: Speed
var _server: ClientServer


func before_each() -> void:
	_world = NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(_world), "")
	_speed = Speed.new(SECONDS)
	_server = ClientServer.new(1000.0, _speed)
	assert_eq(_server.listen(0), OK)


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


## A world that began at midnight, so tick 360 is 06:00 on day 1.
func _calendar() -> Calendar:
	var config := Content.load_object("config", "world")
	config["start_minute_of_day"] = 0
	return Calendar.new(config)


func _connect(port: int) -> Connection:
	var client := Connection.new()
	client.open("127.0.0.1:%d" % port)
	return client


## Runs both ends until the condition holds, for at most 2 seconds.
func _pump(clients: Array, done: Callable) -> void:
	for i in 2000:
		_server.poll(_world)
		for client: Connection in clients:
			client.poll(0.0)
		if done.call():
			return
		OS.delay_msec(1)
	fail_test("never happened")


func _is_mode(mode: String) -> Callable:
	return func() -> bool: return _speed.mode == mode


func test_until_morning_is_the_next_six_o_clock() -> void:
	var calendar := _calendar()
	var expected := {
		0: SIX_IN_THE_MORNING,
		SIX_IN_THE_MORNING - 1: SIX_IN_THE_MORNING,
		SIX_IN_THE_MORNING: DAY + SIX_IN_THE_MORNING,
		DAY - 1: DAY + SIX_IN_THE_MORNING,
	}
	for tick: int in expected:
		var target := Speed.target_tick({"next": "morning"}, tick, calendar)
		assert_eq(target, expected[tick], "from tick %d" % tick)
		assert_eq(calendar.minute_of_day(target), SIX_IN_THE_MORNING)


func test_until_next_season_is_its_first_midnight() -> void:
	var calendar := _calendar()
	var last_minute := 10 * DAY - 1
	for tick: int in [0, 9 * DAY, last_minute]:
		assert_eq(Speed.target_tick({"next": "season"}, tick, calendar), 10 * DAY)
	assert_eq(Speed.target_tick({"next": "season"}, 10 * DAY, calendar), 20 * DAY)
	assert_eq([calendar.season(10 * DAY), calendar.day(10 * DAY)], [2, 1])
	assert_eq(calendar.season(last_minute), 1)
	assert_eq(calendar.year(Speed.target_tick({"next": "season"}, 39 * DAY, calendar)), 2)


func test_targets_with_the_real_start_time() -> void:
	var calendar := _world.calendar  # starts at 06:00
	assert_eq(Speed.target_tick({"next": "morning"}, 0, calendar), DAY)
	assert_eq(calendar.time_text(calendar.next_season(5)), "summer day 1, year 1, 00:00")
	assert_eq(Speed.target_tick({"days": 3.0}, 100, calendar), 100 + 3 * DAY)


func test_clients_wake_the_world_and_the_last_one_leaving_cancels_fast() -> void:
	assert_eq(_speed.mode, "idle")
	var first := _connect(_server.port())
	var second := _connect(_server.port())
	_pump([first, second], func() -> bool: return first.is_open() and second.is_open())
	_pump([first, second], _is_mode("normal"))
	first.send("set_speed", {"mode": "fast", "until": {"days": 2}})
	_pump([first, second], _is_mode("fast"))
	assert_eq(_speed.until_tick, 2 * DAY)
	_pump([first, second], func() -> bool: return _server._watching_count() == 2)
	first.close()
	_pump([second], func() -> bool: return _server.client_count() == 1)
	assert_eq(_speed.mode, "fast", "someone is still watching")
	second.close()
	_pump([], _is_mode("idle"))
	assert_eq(_speed.until_tick, Speed.NO_TARGET)
	var third := _connect(_server.port())
	_pump([third], _is_mode("normal"))


func test_a_connection_that_never_says_hello_does_not_wake_the_world() -> void:
	var stranger := WebSocketPeer.new()
	stranger.connect_to_url("ws://127.0.0.1:%d/v1/client" % _server.port())
	for i in 200:
		_server.poll(_world)
		stranger.poll()
		OS.delay_msec(1)
	assert_eq(stranger.get_ready_state(), WebSocketPeer.STATE_OPEN)
	assert_eq(_speed.mode, "idle")


func test_messages_carry_the_real_speed_and_the_last_set_speed_wins() -> void:
	var client := _connect(_server.port())
	var speeds := []
	client.received.connect(
		func(_type: String, body: Dictionary, _tick: int) -> void:
			if "speed" in body:
				speeds.append([body["speed"]["mode"], body["speed"]["until_tick"]])
	)
	_pump([client], func() -> bool: return speeds.size() == 2)
	assert_eq(speeds, [["normal", null], ["normal", null]], "welcome and the first snapshot")
	client.send("set_speed", {"mode": "fast", "until": {"next": "morning"}})
	client.send("set_speed", {"mode": "fast"})
	_pump([client], _is_mode("fast"))
	_pump([client], func() -> bool: return _speed.until_tick == Speed.NO_TARGET)
	_world.step()
	_pump([client], func() -> bool: return speeds.size() == 3)
	assert_eq(speeds[-1], ["fast", null], "stays on until told otherwise")
	client.send("set_speed", {"mode": "normal"})
	_pump([client], _is_mode("normal"))


func test_bad_set_speed_messages_disconnect_and_change_nothing() -> void:
	var bad_bodies: Array[Dictionary] = [
		{},
		{"mode": "idle"},
		{"mode": 1},
		{"mode": "normal", "until": {"days": 1}},
		{"mode": "fast", "until": {}},
		{"mode": "fast", "until": "morning"},
		{"mode": "fast", "until": {"next": "year"}},
		{"mode": "fast", "until": {"next": 1}},
		{"mode": "fast", "until": {"days": 0}},
		{"mode": "fast", "until": {"days": 41}},
		{"mode": "fast", "until": {"days": 1.5}},
		{"mode": "fast", "until": {"days": 1, "next": "morning"}},
		{"mode": "fast", "extra": 1},
	]
	for body in bad_bodies:
		var client := _connect(_server.port())
		_pump([client], client.is_open)
		client.send("set_speed", body)
		_pump([client], func() -> bool: return not client.close_reason.is_empty())
		assert_eq([client.close_reason, _speed.mode == "fast"], ["bad set_speed", false], str(body))


func test_the_server_returns_to_normal_on_the_target_tick() -> void:
	var fps := Engine.max_fps
	var main: Main = add_child_autofree(Main.new())
	main._client_port = "0"
	main._start_server(DIR)
	Engine.max_fps = fps
	main.set_process(false)
	var client := _connect(main._client_server.port())
	for i in 2000:
		main._process(0.0)
		client.poll(0.0)
		if main._speed.mode == "normal":
			break
		OS.delay_msec(1)
	main._speed.go_fast(100)
	main._process(0.0)
	var modes := {}
	while main._world.tick < 110 and modes.size() < 200:
		main._process(main._speed.seconds_per_tick())
		client.poll(0.0)
		modes[main._world.tick] = main._speed.mode
	assert_eq([modes[99], modes[100], modes[110]], ["fast", "normal", "normal"])


func test_a_day_ends_in_the_same_world_at_every_speed() -> void:
	var results := []
	for mode: String in SECONDS:
		var world := NewWorld.create(Content.load_object("config", "world"))
		NewWorld.populate(world)
		var clock := TickClock.new(10, SECONDS[mode])
		var seconds := 0.0
		while world.tick < DAY:
			for i in clock.advance(0.1):
				world.step()
			seconds += 0.1
		assert_almost_eq(seconds, DAY * float(SECONDS[mode]), 1.0, "a day at %s speed" % mode)
		var states := {}
		for id in world.entities:
			states[id] = world.entities[id].save_state()
		results.append(states)
	assert_eq_deep(results[1], results[0])
	assert_eq_deep(results[2], results[0])


func test_a_check_can_make_fast_quicker_and_nothing_else() -> void:
	var speed := Speed.new({"idle": 15.0, "normal": 5.0, "fast": 0.8})
	speed.set_fast(0.005)
	speed.go_fast()
	assert_eq(speed.seconds_per_tick(), 0.005)
	speed.go_normal()
	assert_eq(speed.seconds_per_tick(), 5.0)


func test_a_world_that_never_idles_goes_on_at_normal() -> void:
	watch_signals(_speed)
	_speed.never_idle()
	assert_eq(_speed.mode, Speed.NORMAL, "from the start")
	_speed.set_client_count(1)
	assert_signal_emitted_with_parameters(_speed, "watched_changed", [true])
	_speed.go_fast(500)
	_speed.set_client_count(0)
	assert_eq(_speed.mode, Speed.NORMAL)
	assert_eq(_speed.until_tick, Speed.NO_TARGET, "a fast-forward ends")
	assert_signal_emitted_with_parameters(_speed, "watched_changed", [false])
	_speed.set_client_count(0)
	assert_signal_emit_count(_speed, "watched_changed", 2)
