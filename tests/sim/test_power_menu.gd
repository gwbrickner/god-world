extends GutTest
## The god's powers in the PC client (#509), against the sim's real client server.

const Client := preload("res://client/client.gd")
const ClientServer := preload("res://client_server.gd")
const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Frames := preload("res://client/look/frames.gd")
const Landing := preload("res://client/look/landing.gd")
const Blessing := preload("res://client/look/blessing.gd")
const NewWorld := preload("res://new_world.gd")
const PowerMenu := preload("res://client/power_menu.gd")
const Speed := preload("res://speed.gd")
const ViewModel := preload("res://client/view_model.gd")
const World := preload("res://world.gd")

const SETTINGS := "user://gut_powers.cfg"
const DREAM := {
	"id": "dream",
	"label": "Send a dream",
	"line": "Somebody dreams of it tonight.",
	"needs": "villager",
	"dangerous": false,
	"asks": ["text"]
}
const COMET := {
	"id": "comet",
	"label": "A comet",
	"line": "It crosses the sky.",
	"needs": "nothing",
	"dangerous": true,
	"asks": ["hour"]
}

var _world: World
var _server: ClientServer
var _client: Client
var _menu: PowerMenu
var _used: Array


func before_each() -> void:
	DirAccess.remove_absolute(SETTINGS)
	_world = NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(_world), "")
	_server = ClientServer.new(1000.0, Speed.new({"idle": 15, "normal": 5, "fast": 0.8}))
	assert_eq(_server.listen(0), OK)
	_client = add_child_autofree(Client.new("127.0.0.1:%d" % _server.port(), SETTINGS))
	_menu = _client.power_menu
	_used = []
	_menu.used.connect(func(wish: Dictionary) -> void: _used.append(wish))
	await _until(func() -> bool: return _client.model.villagers.size() == 8, "the villagers")
	await _frame()


func after_each() -> void:
	DirAccess.remove_absolute(SETTINGS)


func _frame() -> void:
	_server.poll(_world)
	await get_tree().process_frame


func _until(condition: Callable, what: String) -> void:
	var deadline := Time.get_ticks_msec() + 15000
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			fail_test("never happened: %s" % what)
			return
		await _frame()


func _power(id: String) -> Dictionary:
	for power: Dictionary in _client.model.powers:
		if power["id"] == id:
			return power
	fail_test("no power %s" % id)
	return {}


## Looks straight down on a spot, and gives where it is on the screen.
func _look_at(spot: Vector2) -> Vector2:
	var camera := get_viewport().get_camera_3d()
	var ground := _client.model.on_ground(spot)
	camera.position = ground + Vector3(0.0, 30.0, 0.1)
	camera.look_at(ground)
	return camera.unproject_position(ground)


func _click(at: Vector2, button := MOUSE_BUTTON_LEFT, is_pressed := true) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = button
	click.pressed = is_pressed
	click.position = at
	_client._unhandled_input(click)


func _answers() -> Array:
	return _client.view.aim.texts()


func test_every_power_of_the_sim_is_a_card() -> void:
	assert_true(_menu.button.visible)
	assert_eq(_client.model.powers.size(), Content.load_all("powers").size())
	for power: Dictionary in _client.model.powers:
		assert_has(_menu._cards, power["id"])
	_menu.button.pressed.emit()
	assert_true(_menu.cards.visible)
	_click(Vector2(5.0, 5.0))
	assert_false(_menu.cards.visible, "a click beside them closes them")


func test_an_older_sim_has_no_button_and_a_new_power_needs_no_code() -> void:
	var menu: PowerMenu = autofree(PowerMenu.new())
	var model := ViewModel.new()
	menu.show_powers(model)
	assert_false(menu.button.visible)
	model.powers = [DREAM, COMET]
	menu.show_powers(model)
	assert_true(menu.button.visible)
	assert_eq(menu._cards.keys(), ["comet", "dream"])


func test_a_power_has_its_own_icon_or_one_from_the_words_of_its_id() -> void:
	assert_eq(PowerMenu.icon_of("gift_wood"), Frames.icon("powers", "gift_wood"))
	assert_eq(PowerMenu.icon_of("mend_tools"), Frames.icon("items", "tool"))
	assert_eq(PowerMenu.icon_of("something_new"), Frames.part("seal"))


func test_a_gift_lands_where_he_points() -> void:
	var spot := Vector2(6.0, 9.0)
	var at := _look_at(spot)
	_menu.pick(_power("gift_wood"))
	assert_eq(_menu.count.value, 40.0, "the usual number")
	_menu.count.value = 25
	_client.aim_at(at)
	assert_true(_client.view.aim.is_marking())
	assert_almost_eq(_client.view.aim._ring.position.x, spot.x, 0.1)
	_click(at)
	assert_eq(_used.size(), 1)
	assert_eq(_answers(), ["…"], "nothing is said before the sim has")
	assert_true(_client.view.gifts.shapes.is_empty())
	assert_false(_menu.is_holding())
	await _until(func() -> bool: return _answers() != ["…"], "the answer")
	assert_eq(_world.powers.gifts.size(), 1)
	assert_eq(_world.powers.gifts[0]["count"], 25)
	assert_string_contains(_answers()[0], "The god left 25")
	_world.step()
	var lies := func() -> bool: return _client.view.gifts.shapes.size() == 1
	await _until(lies, "the gift")
	var shape: Node3D = _client.view.gifts.shapes.values()[0]
	assert_almost_eq(Vector2(shape.position.x, shape.position.z), spot, Vector2.ONE * 0.2)
	assert_true(shape.get_children().any(func(one: Node) -> bool: return one is Landing))
	assert_eq((shape.get_child(0) as Label3D).text, "25 wood")
	for one in shape.get_children():
		if one is Landing:
			(one as Landing).stop_at(Landing.SECONDS)
	var ground := _client.model.on_ground(spot).y
	assert_ne(ground, 0.0, "it's on a hill")
	assert_almost_eq(shape.position.y, ground, 0.1, "on the ground and not under it")
	_world.powers.gifts.clear()
	_world.step()
	await _until(func() -> bool: return _client.view.gifts.shapes.is_empty(), "it's gone")


func test_what_lay_there_before_does_not_fall_down() -> void:
	_world.powers.use({"power": "gift_food", "at": {"x": 6.0, "z": 9.0}}, _world)
	var other: Client = add_child_autofree(Client.new("127.0.0.1:%d" % _server.port(), SETTINGS))
	await _until(func() -> bool: return other.view.gifts.shapes.size() == 1, "the gift")
	var shape: Node3D = other.view.gifts.shapes.values()[0]
	assert_false(shape.get_children().any(func(one: Node) -> bool: return one is Landing))


func test_no_gift_into_the_sea_or_a_house() -> void:
	_menu.pick(_power("gift_wood"))
	var is_home := func(place: Dictionary) -> bool: return "sleep" in place["provides"]
	var house: Dictionary = _client.model.places.filter(is_home)[0]
	var sea := Vector2(_client.model.island_radius + 15.0, 0.0)
	for spot: Vector2 in [sea, Vector2(house["x"], house["z"])]:
		var at := _look_at(spot)
		_client.aim_at(at)
		assert_false(_client.view.aim.is_marking(), str(spot))
		_click(at)
	assert_eq(_used, [])
	assert_true(_menu.is_holding(), "he can still point somewhere else")


func test_no_gift_behind_a_house_when_he_points_at_its_roof() -> void:
	var is_home := func(place: Dictionary) -> bool: return "sleep" in place["provides"]
	var house: Dictionary = _client.model.places.filter(is_home)[0]
	var middle := _client.model.on_ground(Vector2(house["x"], house["z"]))
	var camera := get_viewport().get_camera_3d()
	camera.position = middle + Vector3(0.0, 9.0, 24.0)
	camera.look_at(middle)
	_menu.pick(_power("gift_wood"))
	var roof := middle + Vector3.UP * (_client.view.room_of(house["id"]).size.y - 0.6)
	_client.aim_at(camera.unproject_position(roof))
	assert_false(_client.view.aim.is_marking())
	_client.aim_at(camera.unproject_position(middle + Vector3(0.0, 0.0, 12.0)))
	assert_true(_client.view.aim.is_marking(), "in front of it is fine")


func test_a_click_finds_somebody_at_the_quarry() -> void:
	var tom: Object = _world.entities["tom"]
	tom.position = _world.spots_at("quarry_1")[0]
	tom.place = "quarry_1"
	tom._path.clear()
	_world.step()
	var is_there := func() -> bool:
		var body: Node3D = _client.view.bodies.get("tom")
		if body == null or not body.visible:
			return false
		return _client.model.position_of("tom").distance_to(tom.position) < 0.5
	await _until(is_there, "tom at the quarry")
	_menu.pick(_power("heal"))
	for i in 8:
		var away := Vector2.from_angle(TAU * i / 8.0) * 14.0
		var at := _client.model.drawn_at("tom")
		var camera := get_viewport().get_camera_3d()
		camera.position = at + Vector3(away.x, 10.0, away.y)
		camera.look_at(at + Vector3.UP)
		_client.aim_at(camera.unproject_position(at + Vector3.UP * 0.8))
		assert_true(_client.view.aim.is_marking(), "from side %d" % i)


func test_an_answer_out_of_the_picture_stands_at_the_bottom() -> void:
	var window := get_tree().root
	var small := window.size  # without a screen it's tiny
	window.size = Vector2i(1280, 720)
	var camera := get_viewport().get_camera_3d()
	camera.position = Vector3(0.0, 20.0, 0.0)
	camera.look_at(Vector3(0.0, 20.0, -50.0))
	var aim := _client.view.aim
	aim.wait_for("x", func() -> Vector3: return Vector3(0.0, 0.0, 60.0))
	aim.say("x", "The god made Tom well again. " + "And everybody was glad about it. ".repeat(3))
	await _frame()
	var paper: Label = aim._answers["x"].label
	var screen := get_viewport().get_visible_rect()
	assert_true(screen.encloses(paper.get_rect()), str(paper.get_rect()))
	assert_gt(paper.get_rect().get_center().y, screen.size.y / 2.0)
	assert_gt(paper.get_line_count(), 1)
	window.size = small


func test_healing_somebody_in_bed_by_name() -> void:
	var tom: Object = _world.entities["tom"]
	tom.sick_until = 5000
	_world.step()
	await _until(func() -> bool: return _client.model.villagers["tom"].health != "", "he's sick")
	_menu.pick(_power("heal"))
	await _frame()
	var first: Button = _menu.names.get_child(0)
	assert_eq(first.text, "Tom Holt (sick)", "whoever isn't well comes first")
	first.pressed.emit()
	assert_eq(_used, [{"power": "heal", "target": "tom"}])
	await _until(func() -> bool: return _answers() != ["…"], "the answer")
	assert_eq(tom.sick_until, 0)
	assert_string_contains(_answers()[0], "Tom")
	var lights := _client.view.find_children("*", "Decal", true, false).filter(
		func(light: Node) -> bool: return light.get_parent() is Blessing
	)
	assert_eq(lights.size(), 1)


func test_a_click_for_a_power_selects_nobody_and_says_why_not() -> void:
	for i in 200:  # until the morning, when people are outside
		_world.step()
	var outside := func() -> Array:
		return _client.view.bodies.keys().filter(
			func(id: String) -> bool: return _client.view.bodies[id].visible
		)
	await _until(func() -> bool: return not outside.call().is_empty(), "somebody outside")
	var id: String = outside.call()[0]
	var at := _look_at(_client.model.position_of(id))
	_menu.pick(_power("heal"))
	_client.aim_at(at)
	assert_true(_client.view.aim.is_marking())
	_click(at)
	assert_eq(_client.model.selected, "")
	assert_eq(_used.size(), 1)
	await _until(func() -> bool: return _answers() != ["…"], "the answer")
	assert_string_contains(_answers()[0], "well already", "in the sim's words")
	var blessed := _client.view.find_children("*", "Decal", true, false).filter(
		func(light: Node) -> bool: return light.get_parent() is Blessing
	)
	assert_true(blessed.is_empty())


func test_blessing_a_building_site() -> void:
	var site := Construction.begin(
		"storehouse", Construction.find_site("storehouse", null, _world), _world
	)
	_world.step()
	await _until(func() -> bool: return not _client.model.projects.is_empty(), "the site")
	await _frame()
	var at := _look_at(site.position)
	_menu.pick(_power("bless_building"))
	_click(at)
	assert_eq(_used, [{"power": "bless_building", "target": site.id}])
	await _until(func() -> bool: return _answers() != ["…"], "the answer")
	assert_gt(int(site.project.get("blessed_until", 0)), 0)


func test_only_places_that_fit_are_offered() -> void:
	var model := ViewModel.new()
	model.places = [
		{"id": "well", "label": "The well", "provides": []},
		{"id": "north_field", "label": "The north field", "provides": []},
	]
	model.fields = {"north_field": "ripe"}
	model.projects = [{"id": "barn", "label": "a barn"}]
	var ids := func(power: Dictionary) -> Array:
		return PowerMenu.places_for(power, model).map(func(one: Array) -> String: return one[2])
	assert_eq(ids.call({"on": "field"}), ["north_field"])
	assert_eq(ids.call({"on": "site"}), ["barn"])
	assert_eq(ids.call({}), ["barn", "north_field", "well"], "an older sim doesn't say")
	assert_eq(ids.call({"on": "bridge"}), ["barn", "north_field", "well"], "a newer one")


func test_it_says_when_there_is_nothing_to_bless() -> void:
	var is_well := func(place: Dictionary) -> bool: return place["id"] == "well"
	var well: Dictionary = _client.model.places.filter(is_well)[0]
	_menu.pick(_power("bless_building").merged({"on": "site"}, true))
	await _frame()
	assert_eq(_menu.hint(), "Nothing is being built right now.")
	var at := _look_at(Vector2(well["x"], well["z"]))
	_client.aim_at(at)
	assert_false(_client.view.aim.is_marking())
	_click(at)
	assert_eq(_used, [])
	assert_true(_menu.is_holding())


func test_a_second_quick_click_and_a_strange_answer_do_nothing() -> void:
	var at := _look_at(Vector2(6.0, 9.0))
	_menu.pick(_power("gift_wood"))
	_client.model.selected = "mira"
	_click(at)
	_click(at)
	assert_eq(_used.size(), 1)
	assert_eq(_client.model.selected, "mira", "it isn't a click on the island either")
	_client._on_received("power_result", {"re": "someone", "done": true, "text": "Hm."}, 0)
	assert_eq(_answers(), ["…"])
	assert_eq(_menu._answer.text, "")


func test_escape_and_a_right_click_put_it_away_but_looking_around_does_not() -> void:
	var middle := Vector2(400.0, 300.0)
	_menu.pick(_power("gift_wood"))
	_click(middle, MOUSE_BUTTON_RIGHT)
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_RIGHT
	drag.relative = Vector2(40.0, 0.0)
	_client._unhandled_input(drag)
	_click(middle, MOUSE_BUTTON_RIGHT, false)
	assert_true(_menu.is_holding(), "he only looked around")
	_click(middle, MOUSE_BUTTON_RIGHT)
	_click(middle, MOUSE_BUTTON_RIGHT, false)
	assert_false(_menu.is_holding())
	_menu.pick(_power("gift_wood"))
	var escape := InputEventAction.new()
	escape.action = "ui_cancel"
	escape.pressed = true
	_client._input(escape)
	assert_false(_menu.is_holding())
	assert_eq(_used, [])


func test_a_dream_needs_words_and_an_omen_can_have_an_hour() -> void:
	_menu.used.disconnect(_client._on_power_used)  # this sim doesn't know them yet
	_menu.pick(DREAM)
	assert_true(_menu.text.visible)
	assert_false(_menu._count_row.visible)
	_menu.point({"target": "mira"})
	assert_eq(_used, [], "it isn't about anything yet")
	assert_string_contains(_menu.hint(), "First write")
	_menu.text.text = "  a white whale "
	_menu.point({"target": "mira"})
	assert_eq(_used, [{"power": "dream", "target": "mira", "text": "a white whale"}])
	_menu.pick(COMET)
	assert_true(_menu.go.visible)
	_menu.hour.select(22)
	_menu.go.pressed.emit()
	assert_eq(_used.size(), 1, "a dangerous one asks once more")
	assert_eq(_menu.hint(), "A comet? This can't be taken back.")
	_menu.no.pressed.emit()
	assert_eq(_used.size(), 1)
	_menu.pick(COMET)
	_menu.hour.select(22)
	_menu.go.pressed.emit()
	_menu.yes.pressed.emit()
	assert_eq(_used[1], {"power": "comet", "hour": 21})


func test_without_a_place_the_answer_is_below() -> void:
	_menu.pick(
		{"id": "smite", "label": "Smite", "line": "", "needs": "nothing", "dangerous": false}
	)
	_menu.go.pressed.emit()
	await _until(func() -> bool: return not _menu._answer.text.is_empty(), "the answer")
	assert_eq(_menu._answer.text, "There's no such power.")
	assert_eq(_answers(), [])
