extends Node
## Entry point for both the headless server and the PC client.
##
## Without --server, --run-ticks or --smoke-test this is the PC client, which
## shows a server's world and has none of its own.
##
## Arguments go after `--`:
##   --connect ADDRESS the client's server, as host or host:port, for this run.
##                     Otherwise it's the one typed into the window last time, or
##                     the staging world.
##   --self-test ADDRESS  check the client against that server, then quit with
##                     exit code 0, or 1 with the reason in the log.
##   --smoke-test      print a marker and quit with exit code 0
##   --server          run the world until stopped: idle with no client connected,
##                     otherwise as fast as the clients ask (see speed.gd)
##   --never-idle      with --server: normal speed with no client connected, too. For the
##                     live world (decision 0054).
##   --run-ticks N     run N ticks as fast as possible, then quit with exit code 0
##   --save-dir PATH   folder for the world's save (default user://saves).
##                     --run-ticks only loads and saves when this is given, so a
##                     quick test can't move the real world forward.
##   --client-port N   with --server: listen for PC clients here instead of on
##                     client_port in content/config/world.json. 0 = any free port.
##   --brain-url URL   with --server: the brain to dial, or "none". Without this
##                     it's DEFAULT_BRAIN_URL. The world runs the same without one.
##   --fast-tick-seconds S  with --server: how long a tick takes at fast instead, for checks
##                     on a throwaway world (#295). Refused unless the save folder has a
##                     file named .throwaway in it. Ticks are the same, only quicker.
##   --start ID        how a new world begins, from content/starts/ (default village). A world
##                     that's there already keeps its own.
##   --stop-file PATH  with --server: save and quit once this file exists.
##                     infra/run-server.sh uses it to pass on SIGTERM, which
##                     kills Godot without telling any script.

const BrainLink := preload("res://brain_link.gd")
const Client := preload("res://client/client.gd")
const ClientSelfTest := preload("res://client/self_test.gd")
const Chats := preload("res://chats.gd")
const ClientServer := preload("res://client_server.gd")
const Commands := preload("res://commands.gd")
const Content := preload("res://content.gd")
const Ideas := preload("res://ideas.gd")
const Meetings := preload("res://meetings.gd")
const Memories := preload("res://memories.gd")
const Minds := preload("res://minds.gd")
const NewWorld := preload("res://new_world.gd")
const Plans := preload("res://plans.gd")
const News := preload("res://news.gd")
const Postman := preload("res://postman.gd")
const Recaps := preload("res://recaps.gd")
const Drift := preload("res://drift.gd")
const Reflections := preload("res://reflections.gd")
const SaveStore := preload("res://save_store.gd")
const Speed := preload("res://speed.gd")
const Starts := preload("res://starts.gd")
const Thoughts := preload("res://thoughts.gd")
const TickClock := preload("res://tick_clock.gd")
const World := preload("res://world.gd")

const SMOKE_TEST_ARG := "--smoke-test"
const SERVER_ARG := "--server"
const RUN_TICKS_ARG := "--run-ticks"
const SAVE_DIR_ARG := "--save-dir"
const NEVER_IDLE_ARG := "--never-idle"
const STOP_FILE_ARG := "--stop-file"
const START_ARG := "--start"
const CLIENT_PORT_ARG := "--client-port"
const FAST_TICK_ARG := "--fast-tick-seconds"
## In a save folder, it says the world in there may be thrown away.
const THROWAWAY_FILE := ".throwaway"
const BRAIN_URL_ARG := "--brain-url"
const CONNECT_ARG := "--connect"
const SELF_TEST_ARG := "--self-test"
const SOUNDS_END := 0.3  # seconds

## A brain on the same machine.
const DEFAULT_BRAIN_URL := "ws://localhost:8765/v1/sim"
const NO_BRAIN := "none"

## The server draws nothing, and ticks are seconds apart. Without a cap the
## headless main loop would run far more often than it needs to.
const SERVER_MAX_FPS := 10

var _world: World
var _clock: TickClock
var _speed: Speed
var _config: Dictionary
var _store: SaveStore  # null when this run doesn't save
var _autosave_every_ticks := 0
var _stop_file := ""
var _client_server: ClientServer
var _brain := BrainLink.new()
var _brain_url := NO_BRAIN
var _commands: Commands
var _memories: Memories
var _thoughts: Thoughts
var _plans: Plans
var _meetings: Meetings
var _reflections: Reflections
var _recaps: Recaps
var _news: News
var _ideas: Ideas
var _minds: Minds
var _chats: Chats
var _postman: Postman
var _fulfilments: Array[Dictionary] = []  # until the requests they're for are closed
var _client_port := ""  # "" = the one in the world settings


func _ready() -> void:
	set_process(false)
	var args := OS.get_cmdline_user_args()
	if SMOKE_TEST_ARG in args:
		print("smoke-test: main scene ready (Godot %s)" % Engine.get_version_info().string)
		get_tree().quit(0)
		return
	for option: String in [SAVE_DIR_ARG, STOP_FILE_ARG, START_ARG]:
		if option in args and _value_of(option, args).is_empty():
			_fail("%s needs a value" % option)
			return
	var save_dir := _value_of(SAVE_DIR_ARG, args)
	if RUN_TICKS_ARG in args:
		_run_ticks(_value_of(RUN_TICKS_ARG, args), save_dir)
	elif SERVER_ARG in args:
		_stop_file = _value_of(STOP_FILE_ARG, args)
		_client_port = _value_of(CLIENT_PORT_ARG, args)
		if CLIENT_PORT_ARG in args and not _client_port.is_valid_int():
			_fail("%s needs a port number" % CLIENT_PORT_ARG)
			return
		_brain_url = _value_of(BRAIN_URL_ARG, args) if BRAIN_URL_ARG in args else DEFAULT_BRAIN_URL
		if _brain_url != NO_BRAIN and not BrainLink.is_url(_brain_url):
			_fail('%s needs a ws:// address, or "%s"' % [BRAIN_URL_ARG, NO_BRAIN])
			return
		var fast_tick := _value_of(FAST_TICK_ARG, args)
		if FAST_TICK_ARG in args and not _is_throwaway(fast_tick, save_dir):
			return
		_start_server(SaveStore.DEFAULT_DIR if save_dir.is_empty() else save_dir)
		if not fast_tick.is_empty() and _speed != null:
			_speed.set_fast(fast_tick.to_float())
		if NEVER_IDLE_ARG in args and _speed != null:
			_speed.never_idle()
			print("server: never idle")
	elif SELF_TEST_ARG in args:
		_test_client(_value_of(SELF_TEST_ARG, args))
	else:
		add_child(Client.new(_value_of(CONNECT_ARG, args)))


func _process(delta: float) -> void:
	for i in _clock.advance(delta):
		_step()
		_speed.on_tick(_world.tick)
	_client_server.poll(_world)
	_brain.poll(delta, _world)
	_minds.poll()
	_chats.poll(_world)
	_close_made_requests()
	_clock.set_seconds_per_tick(_speed.seconds_per_tick())
	if not _stop_file.is_empty() and FileAccess.file_exists(_stop_file):
		set_process(false)
		_finish("server: stopped")


func _test_client(address: String) -> void:
	if address.is_empty():
		_fail("%s needs a server address" % SELF_TEST_ARG)
		return
	var test := ClientSelfTest.new(address)
	test.finished.connect(_on_client_tested.bind(test))
	add_child(test)


func _on_client_tested(problem: String, test: Node) -> void:
	if not problem.is_empty():
		_fail("self-test: %s" % problem)
		return
	print("self-test: the client works")
	# The sound card lets go of a stream a little after it has stopped.
	test.queue_free()
	await get_tree().create_timer(SOUNDS_END).timeout
	get_tree().quit(0)


func _start_server(save_dir: String) -> void:
	_store = SaveStore.new(save_dir)
	if not _open_world():
		return
	_speed = Speed.new(_config["seconds_per_tick"])
	# Full detail only while someone is watching. This happens as they say hello,
	# so even their first snapshot shows everyone where they really are.
	_world.set_light(true)
	_speed.watched_changed.connect(func(is_watched: bool) -> void: _world.set_light(not is_watched))
	if not _listen_for_clients():
		return
	_memories = Memories.new(_world, _brain)
	_thoughts = Thoughts.new(_brain, _config)
	_commands = Commands.new(_client_server, _brain, _thoughts)
	_commands.resume(_world)
	_client_server.request_answered.connect(
		func(world: World, id: String, reply: String) -> void:
			world.requests.answer(id, reply, world)
	)
	_plans = Plans.new(_world, _thoughts)
	_meetings = Meetings.new(_world, _thoughts, _memories, _config)
	_reflections = Reflections.new(_world, _thoughts, Drift.new(_config["drift"]))
	_recaps = Recaps.new(_client_server, _thoughts)
	_news = News.new(_world, _thoughts)
	_ideas = Ideas.new(_world, _thoughts)
	_minds = Minds.new(_brain)
	_postman = Postman.new(_world, _client_server, _thoughts, _config)
	_chats = Chats.new(_world, _client_server, _brain, _thoughts, _commands, _config)
	_client_server.minds = _minds
	_fulfilments = Content.load_all_if_any("fulfilments")
	# A new world is saved right away, so its id lasts from the first start.
	if not _save():
		return
	_clock = TickClock.new(int(_config["max_catchup_ticks_per_frame"]), _speed.seconds_per_tick())
	Engine.max_fps = SERVER_MAX_FPS
	set_process(true)
	print("server: started at tick %d (%s)" % [_world.tick, _world.time_text()])
	print("server: clients can connect on port %d" % _client_server.port())
	if _brain_url != NO_BRAIN:
		_brain.start(_brain_url)


## Once per start, and only when the brain can hear about it: the askers' memories would
## be lost otherwise. Saved right away, so that another start doesn't tell them again.
func _close_made_requests() -> void:
	if _fulfilments.is_empty() or not (_brain.is_open() or _brain_url == NO_BRAIN):
		return
	if _world.requests.close_made(_fulfilments, _world) and not _store.write(_world):
		printerr("ERROR: can't save the closed requests: %s" % _store.error)
	_fulfilments = []


func _listen_for_clients() -> bool:
	_client_server = ClientServer.new(_config["max_snapshots_per_second"], _speed)
	var port := int(_config["client_port"]) if _client_port.is_empty() else _client_port.to_int()
	if port < 0 or port > 65535 or _client_server.listen(port) != OK:
		_fail("can't listen for clients on port %d; is another server running?" % port)
		return false
	return true


func _run_ticks(count: String, save_dir: String) -> void:
	if not count.is_valid_int() or count.to_int() < 0:
		_fail("%s needs a whole number of ticks, 0 or more" % RUN_TICKS_ARG)
		return
	if not save_dir.is_empty():
		_store = SaveStore.new(save_dir)
	if not _open_world():
		return
	for i in count.to_int():
		_step()
	_finish("run-ticks: finished")


func _step() -> void:
	_world.step()
	if _store != null and _world.tick % _autosave_every_ticks == 0 and not _store.write(_world):
		# Keep the world running: the next autosave may work.
		printerr("ERROR: autosave failed at tick %d: %s" % [_world.tick, _store.error])


func _finish(message: String) -> void:
	if _store != null and not _save():
		return
	print("%s at tick %d (%s)" % [message, _world.tick, _world.time_text()])
	get_tree().quit(0)


func _save() -> bool:
	if _store.write(_world):
		return true
	_fail("save failed: %s" % _store.error)
	return false


## Creates the world and loads its save if there is one. A save that can't be
## read stops the run: starting over would abandon a permanent world.
func _open_world() -> bool:
	_config = Content.load_object("config", "world")
	if _config.is_empty():
		_fail("no world settings")
		return false
	_autosave_every_ticks = int(_config["autosave_every_ticks"])
	_world = NewWorld.create(_config)
	return _load_save() and _fill_from_content()


## Loads the world's save, if this run uses saves and there is one.
func _load_save() -> bool:
	if _store == null:
		return true
	var saves := _store.find_saves()
	if saves.is_empty():
		return true
	if saves.size() > 1:
		_fail("more than one save, so which world to run is unclear: %s" % ", ".join(saves))
		return false
	var saved := _store.read(saves[0])
	var problem := _store.error
	if not saved.is_empty():
		NewWorld.upgrade(saved)
		problem = _world.restore(saved)
	if not problem.is_empty():
		_fail("can't load the save: %s" % problem)
		return false
	return true


## Fills a world that has nothing in it: a new one, or one saved before places
## and villagers existed. Any other gets the places that are new in content/.
func _fill_from_content() -> bool:
	var problem := ""
	if _world.entities.is_empty():
		var start := _value_of(START_ARG, OS.get_cmdline_user_args())
		var content_dir := Content.default_dir()
		problem = NewWorld.populate(_world, content_dir, start if start else Starts.VILLAGE)
	else:
		problem = NewWorld.add_new_places(_world)
	if not problem.is_empty():
		_fail("can't make the island: %s" % problem)
		return false
	return true


## The argument after `option`, or "" if there isn't one.
## Whether a faster fast speed may be used with this save folder. Says why not if it can't.
func _is_throwaway(seconds: String, save_dir: String) -> bool:
	if not seconds.is_valid_float() or seconds.to_float() <= 0.0:
		_fail("%s needs a number of seconds above 0" % FAST_TICK_ARG)
		return false
	if save_dir.is_empty() or not FileAccess.file_exists(save_dir.path_join(THROWAWAY_FILE)):
		_fail("%s is only for a save folder with a %s file in it" % [FAST_TICK_ARG, THROWAWAY_FILE])
		return false
	return true


func _value_of(option: String, args: PackedStringArray) -> String:
	var index := args.find(option)
	return args[index + 1] if index >= 0 and index + 1 < args.size() else ""


func _fail(message: String) -> void:
	printerr("ERROR: %s" % message)
	get_tree().quit(1)
