extends GutTest
## The last step of the punishment ladder in the PC client (#330), against the sim's real client
## server: only for somebody who had all the others, and never by a slip.

const Client := preload("res://client/client.gd")
const ClientServer := preload("res://client_server.gd")
const Content := preload("res://content.gd")
const NewWorld := preload("res://new_world.gd")
const PowerMenu := preload("res://client/power_menu.gd")
const Speed := preload("res://speed.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const SETTINGS := "user://gut_last_step.cfg"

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


func _strike() -> Dictionary:
	return _client.model.powers.filter(
		func(power: Dictionary) -> bool: return power["id"] == "strike"
	)[0]


func test_the_last_step_asks_with_the_name_and_only_for_who_had_the_others() -> void:
	_menu.pick(_strike())
	await _frame()
	assert_eq(_menu.names.get_child_count(), 0)
	assert_eq(_menu.hint(), PowerMenu.NOT_YET)
	_menu.put_away()
	_world.powers.use({"power": "warn", "target": "tom", "text": "Stop."}, _world)
	for power: String in ["withhold", "hardship", "sign"]:
		assert_true(_world.powers.use({"power": power, "target": "tom"}, _world)["done"], power)
	(_world.entities["tom"] as Villager).sign_tick -= 1440
	_world.step()
	await _until(
		func() -> bool: return _client.model.villagers["tom"].punished == 4, "tom's fourth step"
	)
	_menu.pick(_strike())
	await _frame()
	assert_eq(_menu.names.get_child_count(), 1)
	(_menu.names.get_child(0) as Button).pressed.emit()
	assert_eq(_used, [], "not yet")
	assert_eq(_menu.hint(), "Strike down: Tom Holt? This can't be taken back.")
	_menu.yes.pressed.emit()
	assert_eq(_used, [{"power": "strike", "target": "tom"}])
	await _until(func() -> bool: return "tom" not in _world.entities, "the lightning")
