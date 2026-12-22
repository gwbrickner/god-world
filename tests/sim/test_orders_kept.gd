extends GutTest
## Orders in the client, across restarts and at both detail levels.

const Content := preload("res://content.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Orders := preload("res://orders.gd")
const SaveStore := preload("res://save_store.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DIR := "user://gut_order_saves"

var _world: World
var _orders: Orders
var _ana: Villager


func before_each() -> void:
	_orders = Orders.new()
	_world = _new_world()
	_ana = _world.entities["ana"]


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


## With `walk_speed` in meters per tick, if given.
func _new_world(walk_speed := 0.0) -> World:
	var config := Content.load_object("config", "world")
	if walk_speed > 0.0:
		config["walk_speed"] = walk_speed
	var world := NewWorld.create(config)
	assert_eq(NewWorld.populate(world), "")
	return world


func _slow_down() -> void:
	_world = _new_world(2.0)
	_ana = _world.entities["ana"]


func _order(action: String, target: Variant = null, who := ["ana"], until := 0) -> Dictionary:
	var order := {"scope": {"villagers": who}, "action": action, "target": target}
	if who.is_empty():
		order["scope"] = {"all": true}
	if until > 0:
		order["until_tick"] = float(until)  # as JSON has it
	return order


func _give(action: String, target: Variant = null, who := ["ana"], until := 0) -> void:
	assert_eq(_orders.hand_out(_order(action, target, who, until), _world), "")


func _run(ticks: int) -> void:
	for i in ticks:
		_world.step()


func _run_to_arrival(villager: Villager) -> void:
	for i in 200:
		if not villager.is_walking():
			return
		_world.step()
	fail_test("%s never arrived" % villager.id)


func _state(world: World) -> Dictionary:
	var all := {}
	for id in world.entities:
		all[id] = world.entities[id].save_state()
	return all


func test_what_the_client_shows() -> void:
	_slow_down()
	_give("go_to", "well", ["ana"], 300)
	assert_eq(Messages.activity_text(_ana, _world), "going to the well (ordered)")
	_run_to_arrival(_ana)
	assert_eq(Messages.activity_text(_ana, _world), "waiting at the well (ordered)")
	_give("go_home", null, ["ana"], 300)
	assert_eq(Messages.activity_text(_ana, _world), "going home (ordered)")
	_run_to_arrival(_ana)
	assert_eq(Messages.activity_text(_ana, _world), "staying home (ordered)")


func test_orders_survive_a_restart() -> void:
	_slow_down()
	_give("go_to", "well", ["ana"], 200)
	_give("go_to", "food_store", ["tom"])
	_run(2)
	assert_true(_ana.is_walking())
	var store := SaveStore.new(DIR)
	assert_true(store.write(_world))
	var loaded := NewWorld.create(Content.load_object("config", "world"))
	loaded.walk_speed = _world.walk_speed
	assert_eq(loaded.restore(store.read(store.path_for(_world.world_id))), "")
	assert_eq(_state(loaded), _state(_world))
	for i in 400:
		_world.step()
		loaded.step()
	assert_eq(_state(loaded), _state(_world))


func test_saves_from_before_orders_still_load() -> void:
	var old := _ana.save_state()
	old.erase("order")
	var loaded := Villager.new()
	loaded.load_state(JSON.parse_string(JSON.stringify(old)))
	assert_eq(loaded.order, {})


func test_orders_play_out_the_same_at_light_detail() -> void:
	var worlds := [_new_world(2.0), _new_world(2.0)]
	worlds[1].world_id = worlds[0].world_id  # chance goes by it
	worlds[1].set_light(true)
	var given := [
		_order("go_to", "well", [], 300),
		_order("go_home", null, ["ana"]),
		_order("go_to", "food_store", ["tom", "ana"], 900),
		_order("carry_on", null, []),
	]
	for i in 1440:
		for world: World in worlds:
			if i % 97 == 50 and i < 97 * given.size():
				assert_eq(_orders.hand_out(given[i / 97], world), "")
			world.step()
		for villager: Villager in worlds[0].entities_of("villager"):
			var other: Villager = worlds[1].entities[villager.id]
			if (
				villager.order != other.order
				or villager.activity != other.activity
				or villager.place != other.place
				or villager.needs != other.needs
			):
				fail_test("%s differs at tick %d" % [villager.id, i])
				return
	pass_test("the same on every tick")


func test_an_order_to_go_to_someone_uses_where_they_really_are() -> void:
	var kinds: Array[Dictionary] = [
		{
			"id": "visit",
			"label": "Visit",
			"hint": "Go to someone.",
			"target": "villager",
			"can_wait": true
		}
	]
	_orders = Orders.new(kinds)
	assert_eq(_orders.menu(_world)[0]["targets"].size(), 8)
	var spots := []
	for is_light: bool in [false, true]:
		_slow_down()
		_world.set_light(is_light)
		var tom: Villager = _world.entities["tom"]
		var start := tom.position
		tom.walk_to("reed_house" if tom.house != "reed_house" else "well", _world)
		_run(4)
		assert_true(tom.is_walking(), "in the middle of a walk")
		_give("visit", "tom", ["ana"], 400)
		assert_ne(tom.position, start)
		assert_almost_eq(_ana.standing_spot().distance_to(tom.position), Orders.BESIDE, 0.01)
		assert_eq(Messages.activity_text(_ana, _world), "going to Tom Holt (ordered)")
		spots.append(_ana.standing_spot())
	assert_almost_eq(spots[1], spots[0], Vector2(0.001, 0.001), "the same at both levels")
	assert_string_contains(
		_orders.hand_out(_order("visit", "ana"), _world), "can't go to themselves"
	)
