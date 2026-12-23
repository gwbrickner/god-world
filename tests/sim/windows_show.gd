extends SceneTree
## The whole PC app with all its windows, on a small world of its own in the same program, with
## something in every window. For looking at the windows on a real screen.
##
##   godot --path sim -s "$PWD/tests/sim/windows_show.gd"
##   godot --path sim -s "$PWD/tests/sim/windows_show.gd" -- --shots <folder>
##
## The second one takes pictures of the app as it opens and with its windows open, and quits.
## Add `--resolution 1920x1080` before the `-s` for another size.

const BrainLink := preload("res://brain_link.gd")
const Client := preload("res://client/client.gd")
const ClientServer := preload("res://client_server.gd")
const Commands := preload("res://commands.gd")
const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const NewWorld := preload("res://new_world.gd")
const Screen := preload("res://client/screen.gd")
const Speed := preload("res://speed.gd")
const World := preload("res://world.gd")

## Game minutes from where it begins to the evening.
const EVENING := 620
## With this argument it's the first morning after a shipwreck, `opening` alone.
const BEACH := "beach"
const SETTINGS := "user://windows_show.cfg"
const RECAP := "Mira and Tom finished the storehouse, and Elsie learned to fish. It rained a lot."

var _world: World
var _server: ClientServer
var _commands: Commands
var _client: Client
var _until_step := 0.0
var _wanted: Array = []  # only these pictures, or all of them


func _init() -> void:
	_world = NewWorld.create(Content.load_object("config", "world"))
	var start := "shipwreck" if BEACH in OS.get_cmdline_user_args() else "village"
	NewWorld.populate(_world, Content.default_dir(), start)
	for i in 180:
		_world.step()
	if start == "village":
		_fill_the_windows()
	_server = ClientServer.new(4.0, Speed.new({"idle": 15, "normal": 5, "fast": 0.8}))
	_server.listen(0)
	_commands = Commands.new(_server, BrainLink.new())
	DirAccess.remove_absolute(SETTINGS)
	_client = Client.new("127.0.0.1:%d" % _server.port(), SETTINGS)
	root.add_child(_client)
	root.size_changed.connect(Screen.fit.bind(root))
	Screen.fit.call_deferred(root)
	var arguments := OS.get_cmdline_user_args()
	if "--shots" in arguments:
		_wanted = arguments.slice(arguments.find("--shots") + 2)
		_take(arguments[arguments.find("--shots") + 1])


func _fill_the_windows() -> void:
	var site := Construction.begin(
		"storehouse", Construction.find_site("storehouse", null, _world), _world
	)
	site.project["minutes"] = 480.0
	var asked := {"building": "house", "near": null, "reason": "We sleep on top of each other."}
	_world.requests.ask_for(_world.entities["mira"], asked, _world)
	_world.requests.post_idea(_world.entities["ana"], "a windmill", "My arms hurt.", _world)
	_world.chronicle.keep(1, "wedding", "Mira and Tom got married", ["mira", "tom"])
	_world.chronicle.add_news(1, "A wedding by the well, and everybody danced.")


func _process(delta: float) -> bool:
	_until_step -= delta
	if _until_step <= 0.0:
		_until_step = 5.0
		_world.step()
	_server.poll(_world)
	return false


func _take(folder: String) -> void:
	while _client.model.tick < 0:
		await process_frame
	# Without a graphics card a frame can take longer than a heartbeat.
	_client.connection._dialer._peer.heartbeat_interval = 0.0
	for one in _server._clients:
		one.peer.heartbeat_interval = 0.0
	_client.view._plants.finish()
	await _shot(folder, "opening")
	if "opening_evening" in _wanted:
		for i in EVENING:
			_world.step()
		_until_step = 0.0
		await _shot(folder, "opening_evening")
	if "news" in _wanted:
		var line := "Tom, Ana and Mira started a storehouse by the well"
		_client.news_sign._waiting.append({"kind": "started", "text": line, "x": 0.0, "z": 0.0})
		await _shot(folder, "news")
	_client.village_column.ask.button_pressed = true
	_client.select("mira")
	await _shot(folder, "note_and_card")
	_client.village_column.ask.button_pressed = false
	_client.village_column.village.more.button_pressed = true
	_client.select("")
	_client.chronicle.toggle()
	_client.speed_panel.calendar.button_pressed = true
	_client._keys.visible = true
	await _shot(folder, "chronicle")
	_client.speed_panel.calendar.button_pressed = false
	_client._keys.visible = false
	_client.village_column.village.more.button_pressed = false
	_client.chronicle.toggle()
	_client.chronicle.tabs.current_tab = 1
	_client.model.recap = RECAP
	_client.command_box.open()
	await _shot(folder, "recap_and_command")
	quit()


func _shot(folder: String, name: String) -> void:
	if not _wanted.is_empty() and name not in _wanted:
		return
	await create_timer(1.0).timeout
	for i in 6:
		await process_frame
	root.get_texture().get_image().save_png(folder.path_join("%s.png" % name))
	print("saved ", name)
