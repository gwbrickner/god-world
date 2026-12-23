extends GutTest
## How he gets to somebody: a double click, and the list of everybody who lives here (#646).

const Client := preload("res://client/client.gd")

const SETTINGS := "user://gut_ways_client.cfg"
const SPEED := {"mode": "normal", "until_tick": null, "until_text": null}
const WHO := {"tom": "holt", "mira": "holt", "ana": "fenn"}

var _client: Client
var _tick := 0


func before_each() -> void:
	DirAccess.remove_absolute(SETTINGS)
	_tick = 0
	_client = add_child_autofree(Client.new("127.0.0.1:1", SETTINGS))
	_client.set_process(false)
	_welcome("one")


func after_each() -> void:
	DirAccess.remove_absolute(SETTINGS)


func _welcome(world_id: String) -> void:
	var body := {"world_id": world_id, "time_text": "", "speed": SPEED, "tick": 0}
	_client._on_received("welcome", body, 0)
	var house := {"id": "h", "label": "The house", "x": 20.0, "z": 0.0, "radius": 4.0}
	house.merge({"provides": ["sleep"], "building": "house", "w": 6, "d": 5})
	var villagers := []
	for id: String in WHO:
		var full := "%s %s" % [id.capitalize(), WHO[id].capitalize()]
		villagers.append({"id": id, "name": full, "family": WHO[id]})
	var statics := {"island_radius": 60.0, "places": [house], "villagers": villagers}
	_client._on_received("world_static", statics, 0)
	_minute()


## Ana is at home, and the others are outside. `more` is for Tom.
func _minute(more := {}) -> void:
	_tick += 1
	var tom := {"id": "tom", "x": 5.0, "z": 5.0, "activity": "chopping wood", "needs": {}}
	var mira := {"id": "mira", "x": -9.0, "z": 5.0, "activity": "fishing", "needs": {}}
	var ana := {"id": "ana", "x": 20.0, "z": 0.0, "activity": "sleeping", "needs": {}}
	ana.merge({"inside": true, "place": "h", "doing": "sleep"})
	var body := {"time_text": "", "speed": SPEED, "villagers": [tom.merged(more, true), mira, ana]}
	body["stores"] = {"h": {"food": 3}}
	_client._on_received("snapshot", body, _tick)
	_client.view._process(0.05)
	_client.village_column.show_village(_client.model)


func _click(is_double: bool) -> InputEventMouseButton:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.double_click = is_double
	return click


func _camera() -> Object:
	return _client.view._camera


func _glide() -> void:
	if _camera()._glide != null:
		_camera()._glide.custom_step(10.0)


func test_a_double_click_goes_along_with_whom_the_first_click_chose() -> void:
	_client.select("tom")
	_client._clicked = ["tom", Time.get_ticks_msec()]
	# By now he's somewhere else, and his card lies under the mouse.
	_minute({"x": 8.0})
	_client._input(_click(true))
	assert_true(_camera().is_following())
	assert_eq(_client.model.selected, "tom")


func test_a_double_click_on_nobody_or_much_later_follows_nobody() -> void:
	_client._clicked = ["", Time.get_ticks_msec()]
	_client._input(_click(true))
	assert_false(_camera().is_following())
	_client.select("tom")
	_client._clicked = ["tom", Time.get_ticks_msec() - 5000]
	_client._input(_click(true))
	assert_false(_camera().is_following())
	_client._clicked = ["tom", Time.get_ticks_msec()]
	_client._input(_click(false))
	assert_false(_camera().is_following(), "one click only chooses")


func test_everybody_is_in_the_list_by_family() -> void:
	var people: Object = _client.village_column.village.people
	assert_eq(people.text(), "Fenn\nAna · sleeping\nHolt\nMira · fishing\nTom · chopping wood")
	var row: Button = people._rows["tom"]
	_minute({"activity": "talking"})
	assert_string_contains(people.text(), "Tom · talking")
	assert_eq(people._rows["tom"], row, "not made again, or a click would miss it")


func test_a_click_in_the_list_flies_to_them_and_opens_their_card() -> void:
	var people: Object = _client.village_column.village.people
	people._rows["mira"].gui_input.emit(_click(false))
	assert_eq(_client.model.selected, "mira")
	_glide()
	var at: Vector3 = _camera().position
	assert_between(Vector2(at.x, at.z).distance_to(Vector2(-9.0, 5.0)), 1.5, 7.0)
	var ahead: Vector3 = -_camera().basis.z
	assert_gt(ahead.dot((Vector3(-9.0, 1.0, 5.0) - at).normalized()), 0.95, "she's in the middle")
	assert_false(_camera().is_following())
	people._rows["mira"].gui_input.emit(_click(true))
	assert_true(_camera().is_following())


func test_for_somebody_inside_it_flies_to_the_house() -> void:
	_client.village_column.village.people._rows["ana"].gui_input.emit(_click(false))
	assert_eq(_client.model.selected, "ana")
	_glide()
	var at: Vector3 = _camera().position
	assert_between(Vector2(at.x, at.z).distance_to(Vector2(20.0, 0.0)), 5.0, 16.0)


func test_it_arrives_where_somebody_walking_is_by_then() -> void:
	var camera := _camera()
	_client.village_column.village.people._rows["mira"].gui_input.emit(_click(false))
	camera._glide.custom_step(0.5)
	var body: Node3D = _client.view.bodies["mira"]
	body.position += Vector3(-6.0, 0.0, 3.0)
	_glide()
	var face: Vector3 = body.position + Vector3.UP * 0.8
	var way: Vector3 = face - camera.position
	assert_lt(way.length(), 7.0)
	assert_gt((-camera.basis.z).dot(way.normalized()), 0.95, "she's in the middle")
	assert_false(camera.is_following())


func test_going_along_starts_without_a_jump_at_the_end_of_the_glide() -> void:
	var camera := _camera()
	_client.view.viewpoint.follow("mira", _client.view.bodies)
	camera._glide.custom_step(0.5)
	_client.view.bodies["mira"].position += Vector3(-6.0, 0.0, 3.0)
	_glide()
	var before: Vector3 = camera.position
	camera._go_along()
	assert_almost_eq(camera.position, before, Vector3.ONE * 0.01)


func test_a_double_click_on_somebody_inside_goes_along_once_they_come_out() -> void:
	var people: Object = _client.village_column.village.people
	for is_double: bool in [false, true]:
		people._rows["ana"].gui_input.emit(_click(is_double))
	_glide()
	_camera()._go_along()
	assert_false(_camera().is_following(), "at the house, for now")
	var body: Node3D = _client.view.bodies["ana"]
	body.visible = true
	_camera()._go_along()
	assert_true(_camera().is_following())


func test_it_waits_no_longer_when_he_flies_on_or_looks_at_somebody_else() -> void:
	var people: Object = _client.village_column.village.people
	var body: Node3D = _client.view.bodies["ana"]
	for way: String in ["flies", "chooses"]:
		body.visible = false
		_client.select("")
		people._rows["ana"].gui_input.emit(_click(true))
		if way == "flies":
			_camera().fly(Vector3.LEFT, 1.0)
		else:
			_client.select("tom")
		body.visible = true
		_camera()._go_along()
		assert_false(_camera().is_following(), way)


func test_a_new_world_at_the_same_address_opens_at_its_own_view() -> void:
	_client._shown_address = _client.connection.address
	_camera().arrive_at(Transform3D(Basis(), Vector3(33.0, 7.0, -12.0)))
	_client._write_down_seen_tick()
	_welcome("one")
	assert_almost_eq(_camera().position, Vector3(33.0, 7.0, -12.0), Vector3.ONE * 0.01, "the same")
	_welcome("two")
	assert_gt(_camera().position.distance_to(Vector3(33.0, 7.0, -12.0)), 5.0, "another world")
