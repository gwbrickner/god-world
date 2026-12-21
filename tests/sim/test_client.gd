extends GutTest
## The whole PC client against the sim's real client server, in one process.

const Client := preload("res://client/client.gd")
const BrainLink := preload("res://brain_link.gd")
const ClientServer := preload("res://client_server.gd")
const Commands := preload("res://commands.gd")
const Connection := preload("res://client/connection.gd")
const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const NewWorld := preload("res://new_world.gd")
const SelfTest := preload("res://client/self_test.gd")
const Speed := preload("res://speed.gd")
const World := preload("res://world.gd")

const SETTINGS := "user://gut_client.cfg"

var _world: World
var _speed: Speed
var _server: ClientServer
var _commands: Commands  # without a brain, so every command fails
var _client: Client


func before_each() -> void:
	_speed = Speed.new({"idle": 15, "normal": 5, "fast": 0.8})
	_world = NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(_world), "")
	_server = ClientServer.new(1000.0, _speed)
	assert_eq(_server.listen(0), OK)
	_commands = Commands.new(_server, BrainLink.new())
	_client = add_child_autofree(Client.new("127.0.0.1:%d" % _server.port(), SETTINGS))


func after_each() -> void:
	DirAccess.remove_absolute(SETTINGS)


## Runs frames until the condition holds. Fails the test after 5 seconds.
func _until(condition: Callable, what: String) -> bool:
	var deadline := Time.get_ticks_msec() + 5000
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			fail_test("never happened: %s" % what)
			return false
		if _server != null:
			_server.poll(_world)
		await get_tree().process_frame
	return true


func _is_showing(tick: int) -> bool:
	return _client.model.tick == tick and _client.model.villagers.size() == 8


func test_shows_the_servers_villagers_as_they_live() -> void:
	assert_string_contains(_client.status_text(), "Connecting to 127.0.0.1")
	if not await _until(_is_showing.bind(0), "first snapshot"):
		return
	for i in 3:
		_world.step()
	await _until(_is_showing.bind(3), "newest snapshot")
	assert_eq(_client.status_text(), _world.time_text())
	for id: String in _client.model.villagers:
		var where: Vector2 = _world.entities[id].position
		assert_almost_eq(_client.model.villagers[id].to, where, Vector2(0.001, 0.001), id)


func test_clicking_a_villager_opens_the_inspector_and_keeps_it_current() -> void:
	if not await _until(_is_showing.bind(0), "first snapshot"):
		return
	await get_tree().process_frame
	var camera := get_viewport().get_camera_3d()
	var spot := _client.model.position_of("tom")
	camera.position = Vector3(spot.x, 1.0, spot.y) + Vector3(0.0, 40.0, 0.1)
	camera.look_at(Vector3(spot.x, 1.0, spot.y))
	_click(camera.unproject_position(Vector3(spot.x, 0.9, spot.y)))
	assert_eq(_client.model.selected, "tom")
	var has_details := func() -> bool: return not _client.model.details.is_empty()
	await _until(has_details, "the details")
	var tom: Object = _world.entities["tom"]
	await get_tree().process_frame
	assert_string_contains(_client.inspector.text(), "age %d" % tom.age)

	tom.set_need("hunger", 33.0)
	_world.step()
	await _until(_is_showing.bind(1), "the next tick")
	await get_tree().process_frame
	assert_string_contains(_client.inspector.text(), "hunger %d" % roundi(tom.needs["hunger"]))
	_click(camera.unproject_position(Vector3(spot.x + 12.0, 0.0, spot.y + 12.0)))
	assert_eq(_client.model.selected, "", "a click on the grass closes it")


func _click(at: Vector2) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = at
	_client._unhandled_input(click)


func test_comes_back_after_the_server_restarts() -> void:
	if not await _until(_is_showing.bind(0), "first snapshot"):
		return
	var port := _server.port()
	_server = null
	_commands = null  # it holds on to the server
	await _until(func() -> bool: return not _client.connection.is_open(), "losing the server")
	assert_string_contains(_client.status_text(), "Connecting to")
	_world.step()
	_server = ClientServer.new(1000.0, _speed)
	assert_eq(_server.listen(port), OK)
	_client.connection.poll(Connection.RETRY_SECONDS)
	await _until(_is_showing.bind(1), "a snapshot from the new server")


func test_opening_and_closing_changes_nothing_in_the_world() -> void:
	var alone := NewWorld.create(Content.load_object("config", "world"))
	NewWorld.populate(alone)
	if not await _until(_is_showing.bind(0), "first snapshot"):
		return
	_client.select("ana")
	for i in 50:
		_world.step()
		alone.step()
	await _until(_is_showing.bind(50), "tick 50")
	_client.connection.close()
	for i in 50:
		_world.step()
		alone.step()
	for id in alone.entities:
		assert_eq(_world.entities[id].save_state(), alone.entities[id].save_state(), id)


func test_a_typed_address_is_remembered() -> void:
	_client.use_address("not an address")
	assert_false(FileAccess.file_exists(SETTINGS))
	_client.use_address("127.0.0.1:%d" % _server.port())
	var next: Client = add_child_autofree(Client.new("", SETTINGS))
	assert_eq(next.connection.address, "127.0.0.1:%d" % _server.port())
	var first: Client = add_child_autofree(Client.new("", "user://no_such_file.cfg"))
	assert_eq(first.connection.address, Client.DEFAULT_ADDRESS)


func test_the_self_test_passes_and_notices_a_misplaced_drawing() -> void:
	var test: SelfTest = add_child_autofree(SelfTest.new("127.0.0.1:%d" % _server.port()))
	var results: Array[String] = []
	test.finished.connect(func(problem: String) -> void: results.append(problem))
	if not await _until(func() -> bool: return test.client.model.tick == 0, "first snapshot"):
		return
	_world.step()
	if not await _until(func() -> bool: return not results.is_empty(), "a result"):
		return
	assert_eq(results, [""] as Array[String])
	test.client.set_process(false)
	test.client.view.set_process(false)
	test.client.view.bodies["tom"].position.x += 100.0
	assert_string_contains(test.scene_problem(), "tom")
	test.client.view.place_shapes["well"].position.x += 1.0
	assert_string_contains(test.scene_problem(), "well")


func test_the_self_test_compares_the_panels_with_the_snapshot() -> void:
	var site := Construction.begin(
		"storehouse", Construction.find_site("storehouse", null, _world), _world
	)
	site.project["minutes"] = 480.0  # half of it
	var asked := {"building": "house", "near": null, "reason": "We sleep on top of each other."}
	assert_true(_world.proposals.open(_world.entities["mira"], asked, _world))
	var test: SelfTest = add_child_autofree(SelfTest.new("127.0.0.1:%d" % _server.port()))
	var results: Array[String] = []
	test.finished.connect(func(problem: String) -> void: results.append(problem))
	if not await _until(func() -> bool: return test.client.model.tick == 0, "first snapshot"):
		return
	_world.step()
	if not await _until(func() -> bool: return not results.is_empty(), "a result"):
		return
	assert_eq(results, [""] as Array[String])
	var shown := test.client.village_column.village.text()
	assert_string_contains(shown, "Food store: 90 food")
	assert_string_contains(
		shown, "Storehouse: walls, 50%, needs 10 stone, 30 wood, nobody building"
	)
	assert_string_contains(shown, "Left to gather: ")
	test.client.set_process(false)
	test.client.model.stores = {}
	test.client.village_column.village.show_village(test.client.model)
	assert_string_contains(test.village_problem(), "doesn't show: 90 food")
	test.client.model.stores = {"food_store": {"food": 90}}
	test.client.village_column.village.show_village(test.client.model)
	assert_eq(test.village_problem(), "")
	test.client.model.proposals = []
	test.client.village_column.proposals.show_proposals(test.client.model)
	assert_string_contains(test.village_problem(), "the proposals don't show: Mira Holt")


func test_a_building_site_is_drawn_and_then_the_building() -> void:
	if not await _until(_is_showing.bind(0), "first snapshot"):
		return
	var spot := Construction.find_site("storehouse", null, _world)
	var site := Construction.begin("storehouse", spot, _world)
	site.project["minutes"] = 480.0  # half of it
	_world.step()
	var is_drawn := func(shapes: Dictionary) -> bool: return site.id in shapes
	if not await _until(is_drawn.bind(_client.view.project_shapes), "the site"):
		return
	var shape: MeshInstance3D = _client.view.project_shapes[site.id]
	assert_eq(shape.mesh.size, Vector3(5.0, 1.5, 4.0))
	assert_eq((shape.get_child(0) as Label3D).text, "storehouse: walls, 50%")
	assert_does_not_have(_client.view.place_shapes, site.id)
	site.finish(Construction.kind("storehouse")["place"])
	_world.step()
	if not await _until(is_drawn.bind(_client.view.place_shapes), "the storehouse"):
		return
	await get_tree().process_frame
	assert_eq(_client.view.place_shapes[site.id].mesh.size, Vector3(5.0, 3.0, 4.0))
	assert_eq(_client.view.project_shapes.size(), 0)


func test_a_proposal_can_be_answered() -> void:
	if not await _until(_is_showing.bind(0), "first snapshot"):
		return
	var asked := {"building": "storehouse", "near": "forest_1", "reason": "Logs everywhere!"}
	assert_true(_world.proposals.open(_world.entities["mira"], asked, _world))
	var answers := []
	_server.proposal_answered.connect(
		func(_w: World, id: String, is_approved: bool) -> void: answers.append([id, is_approved])
	)
	_world.step()
	var panel := _client.village_column.proposals
	if not await _until(func() -> bool: return not panel.approve.is_empty(), "the proposal"):
		return
	assert_string_contains(panel.text(), "Mira Holt asks for a storehouse, near The forest")
	assert_string_contains(panel.text(), "Logs everywhere!")
	assert_string_contains(panel.text(), "2 builders, 30 wood")
	var id := "proposal-mira-0"
	panel.approve[id].pressed.emit()
	await _until(func() -> bool: return not answers.is_empty(), "the answer")
	assert_eq(answers, [[id, true]])
	await get_tree().process_frame
	assert_false(panel.approve[id].visible, "only once")
	_world.entities["mira"].proposal = {}
	_world.step()
	await _until(func() -> bool: return panel.approve.is_empty(), "an empty panel")


func test_the_speed_buttons_change_the_worlds_speed() -> void:
	if not await _until(_is_showing.bind(0), "first snapshot"):
		return
	var panel := _client.speed_panel
	await get_tree().process_frame
	assert_eq(panel.text_for(_client.model), "Normal speed")
	panel.season.pressed.emit()
	assert_eq(panel.text_for(_client.model), "Normal speed (fast-forward requested…)")
	await _until(func() -> bool: return _speed.mode == "fast", "the server going fast")
	_world.step()
	await _until(_is_showing.bind(1), "the next snapshot")
	assert_eq(panel.text_for(_client.model), "Fast-forward until summer day 1, year 1, 00:00")
	panel.normal.pressed.emit()
	await _until(func() -> bool: return _speed.mode == "normal", "back to normal")
