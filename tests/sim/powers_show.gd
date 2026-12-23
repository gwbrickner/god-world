extends SceneTree
## The PC app on a small world of its own in the same program, for trying the god's powers: with
## somebody ill in bed and a building site to bless. Nothing here touches a real world.
##
##   godot --path sim -s "$PWD/tests/sim/powers_show.gd"
##   godot --path sim -s "$PWD/tests/sim/powers_show.gd" -- --shots <folder> landing gift
##
## The second one takes pictures of each step, or only of these, and quits.

const Blessing := preload("res://client/look/blessing.gd")
const BrainLink := preload("res://brain_link.gd")
const Client := preload("res://client/client.gd")
const ClientServer := preload("res://client_server.gd")
const Commands := preload("res://commands.gd")
const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Landing := preload("res://client/look/landing.gd")
const NewWorld := preload("res://new_world.gd")
const Screen := preload("res://client/screen.gd")
const Speed := preload("res://speed.gd")
const World := preload("res://world.gd")

const SETTINGS := "user://powers_show.cfg"
const START_MINUTES := 200
const SECONDS_PER_MINUTE := 5.0
const SPOT := Vector2(5.0, 9.0)
const UP := Vector3(0.0, 4.0, 0.0)
const EYE := Vector3(0.6, 4.0, 7.5)  # from what's looked at

var _world: World
var _server: ClientServer
var _commands: Commands
var _client: Client
var _site_at := Vector2.ZERO
var _until_step := 0.0
var _wanted: Array = []  # only these pictures, or all of them


func _init() -> void:
	_world = NewWorld.create(Content.load_object("config", "world"))
	NewWorld.populate(_world)
	for i in START_MINUTES:
		_world.step()
	var site := Construction.begin(
		"storehouse", Construction.find_site("storehouse", null, _world), _world
	)
	_site_at = site.position
	_world.entities["tom"].sick_until = _world.tick + 9000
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


func _process(delta: float) -> bool:
	_until_step -= delta
	if _until_step <= 0.0:
		_until_step = SECONDS_PER_MINUTE
		_world.step()
	_server.poll(_world)
	return false


func _take(folder: String) -> void:
	while _client.model.tick < 0:
		await process_frame
	await process_frame
	# Without a graphics card a frame can take longer than a heartbeat.
	_client.connection._dialer._peer.heartbeat_interval = 0.0
	for one in _server._clients:
		one.peer.heartbeat_interval = 0.0
	_client.view._plants.finish()
	_client.power_menu.cards.show()
	_look(SPOT)
	await _shot(folder, "cards")
	_client.power_menu.pick(_power("gift_food"))
	await _shot(folder, "aim", _look(SPOT))
	_client._point_at(_look(SPOT))
	await _answered()
	while _client.view.gifts.shapes.is_empty():
		_until_step = 0.0
		await process_frame
	var gift: Node3D = _client.view.gifts.shapes.values()[0]
	for one in gift.get_children():
		if one is Landing:
			(one as Landing).stop_at(0.62)
			await _shot(folder, "landing")
			(one as Landing).stop_at(1.3)
			await _shot(folder, "gift")
			(one as Landing).set_process(true)
	_client.view.aim.forget()
	_client.power_menu.pick(_power("bless_building"))
	await _shot(folder, "aim_building", _look(_site_at))
	_client._point_at(_look(_site_at))
	await _answered()
	while _client.view._god_looks._glimmers.is_empty():
		_until_step = 0.0
		await process_frame
	for one in _client.view.find_children("*", "Decal", true, false):
		if one.get_parent() is Blessing:
			(one.get_parent() as Blessing).stop_at(2.0)
	await _shot(folder, "blessing")
	_client.view.aim.forget()
	_client.power_menu.pick(_power("heal"))
	await _shot(folder, "heal", _look(SPOT))
	_client.power_menu.put_away()
	await _show_night(folder)
	quit()


## Tom dreams what the god sent him, under an omen. The world stands still for it.
func _show_night(folder: String) -> void:
	_until_step = INF
	var model := _client.model
	model.dreaming = ["tom"]
	model.has_omen = true
	model.minute_of_day = 1400
	model.snapshot_version += 1
	_client.view._daylight.skip()
	_client.view._daylight._mood.hold(1.0)
	for home: String in model.homes:
		if "tom" in model.homes[home]["residents"]:
			var room := _client.view.room_of(home)
			var camera := root.get_camera_3d()
			camera.look_at_from_position(
				room.position + Vector3(5.0, 4.5, 12.0), room.position + UP
			)
	while _client.view._god_looks._dreams.is_empty():
		await process_frame
	for dream: Node3D in _client.view._god_looks._dreams.values():
		dream.call("stop_at", 5.0)
	await _shot(folder, "dream_and_omen")


func _answered() -> void:
	while "…" in _client.view.aim.texts():
		await process_frame


func _power(id: String) -> Dictionary:
	return _client.model.powers.filter(func(power: Dictionary) -> bool: return power["id"] == id)[0]


## Puts the camera in front of a spot, and gives where that is on the screen.
func _look(spot: Vector2) -> Vector2:
	var ground := _client.model.on_ground(spot)
	var camera := root.get_camera_3d()
	camera.look_at_from_position(ground + EYE, ground)
	return camera.unproject_position(ground)


## `aimed` is where the mouse would be.
func _shot(folder: String, name: String, aimed := Vector2.INF) -> void:
	if not _wanted.is_empty() and name not in _wanted:
		return
	for i in 5:
		await process_frame
		_client.aim_at(aimed)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join("%s.png" % name))
	print("saved ", name)
