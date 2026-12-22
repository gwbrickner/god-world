extends GutTest
## Goods in the village's stores, and villagers reserving and carrying them (#186).

const Content := preload("res://content.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Orders := preload("res://orders.gd")
const Pushback := preload("res://pushback.gd")
const SaveStore := preload("res://save_store.gd")
const Speed := preload("res://speed.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DIR := "user://gut_goods_saves"
const STORE := "food_store"
const BEDTIME := 16 * 60

var _world: World
var _ana: Villager
var _tom: Villager


func before_each() -> void:
	_world = _new_world()
	_world.cold.is_on = false  # fires would burn the wood counted here
	_ana = _world.entities["ana"]
	_tom = _world.entities["tom"]


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func _new_world() -> World:
	var config := Content.load_object("config", "world")
	config["starting_stock"] = {}
	var world := NewWorld.create(config)
	assert_eq(NewWorld.populate(world), "")
	return world


func _put_at_store(villager: Villager) -> void:
	villager.position = _world.free_spot_at(STORE, villager.position, villager)
	villager.place = STORE


## As if someone had brought them.
func _stock(item: String, count: int) -> void:
	var elsie: Villager = _world.entities["elsie"]
	var before := [elsie.position, elsie.place]
	_put_at_store(elsie)
	_world.stores.make(elsie, item, count)
	assert_eq(_world.stores.put(elsie, item, count, _world), count)
	elsie.position = before[0]
	elsie.place = before[1]


func _in_store(item: String) -> int:
	return _world.entities[STORE].stock.get(item, 0)


## At every spot that can run out.
func _left_to_gather() -> Dictionary:
	var left := {}
	for place in Content.load_all("places"):
		if "amount" in place.get("resource", {}):
			left[place["id"]] = int(place["resource"]["amount"])
	assert_gt(left.size(), 0)
	return left


func test_goods_go_from_hand_to_store_to_hand_and_are_used() -> void:
	_put_at_store(_ana)
	_world.stores.make(_ana, "wood", 5)
	assert_eq(_world.stores.put(_ana, "wood", 3, _world), 3)
	assert_eq([_ana.carrying, _in_store("wood")], [{"wood": 2}, 3])
	assert_eq(_world.stores.put(_ana, "wood", 9, _world), 2, "no more than they have")
	assert_eq([_ana.carrying, _in_store("wood")], [{}, 5])

	_put_at_store(_tom)
	assert_eq(_world.stores.take(_tom, _world), 0, "nothing reserved")
	assert_eq(_world.stores.reserve(_tom, STORE, "wood", 4, _world), 4)
	assert_eq(_in_store("wood"), 5, "still there")
	assert_eq(_world.stores.take(_tom, _world), 4)
	assert_eq([_tom.carrying, _tom.reserved, _in_store("wood")], [{"wood": 4}, {}, 1])
	assert_eq(_world.stores.take(_tom, _world), 0, "only once")
	assert_eq(_world.stores.use(_tom, "wood", 3), 3)
	assert_eq(_world.stores.use(_tom, "wood", 3), 1)
	assert_eq(_world.stores.save_rows(), [["wood", 5, 4]])


func test_only_one_of_two_gets_the_last_one() -> void:
	_stock("wood", 1)
	assert_eq(_world.stores.reserve(_ana, STORE, "wood", 1, _world), 1)
	assert_eq(_world.stores.reserve(_tom, STORE, "wood", 1, _world), 0)
	_put_at_store(_tom)
	assert_eq(_world.stores.take(_tom, _world), 0)
	_put_at_store(_ana)
	assert_eq(_world.stores.take(_ana, _world), 1)
	assert_eq(_in_store("wood"), 0)


func test_a_reservation_gets_what_is_left_and_replaces_the_older_one() -> void:
	_stock("wood", 5)
	_stock("stone", 1)
	assert_eq(_world.stores.reserve(_ana, STORE, "wood", 3, _world), 3)
	assert_eq(_world.stores.reserve(_tom, STORE, "wood", 4, _world), 2)
	assert_eq(_world.stores.reserve(_ana, STORE, "wood", 4, _world), 3, "their own doesn't count")
	assert_eq(_world.stores.reserve(_ana, STORE, "stone", 1, _world), 1)
	assert_eq(_world.stores.available(STORE, "wood", _world), 3)


func test_goods_are_only_kept_and_taken_at_a_store() -> void:
	_world.stores.make(_ana, "wood", 2)
	assert_eq(_world.stores.put(_ana, "wood", 2, _world), 0, "at home")
	assert_true(_ana.walk_to(STORE, _world))
	assert_eq(_world.stores.put(_ana, "wood", 2, _world), 0, "on the way")
	assert_eq(_ana.carrying, {"wood": 2})
	_stock("stone", 2)
	assert_eq(_world.stores.reserve(_tom, "well", "stone", 1, _world), 0)
	assert_eq(_world.stores.reserve(_tom, STORE, "stone", 1, _world), 1)
	assert_eq(_world.stores.take(_tom, _world), 0, "not there yet")
	assert_eq(_tom.reserved["count"], 1)


func test_a_reservation_runs_out() -> void:
	_stock("wood", 1)
	_world.stores.reserve(_ana, STORE, "wood", 1, _world)
	var minutes: int = Content.load_object("config", "world")["reservation_minutes"]
	_ana.set_need("hunger", 100.0)
	for i in minutes - 1:
		_world.step()
	assert_eq(_ana.reserved["count"], 1)
	_world.step()
	assert_eq(_ana.reserved, {})
	assert_eq(_world.stores.reserve(_tom, STORE, "wood", 1, _world), 1)


func test_an_order_lets_go_of_a_reservation() -> void:
	_stock("wood", 1)
	_world.stores.reserve(_ana, STORE, "wood", 1, _world)
	var order := {"scope": {"villagers": ["ana"]}, "action": "go_to", "target": "well"}
	assert_eq(Orders.new().hand_out(order, _world), "")
	assert_eq(_ana.reserved, {})


func test_refusing_lets_go_of_a_reservation() -> void:
	_stock("wood", 1)
	_world.stores.reserve(_ana, STORE, "wood", 1, _world)
	var order := {"id": "go_to", "target": "well", "until_tick": 0}
	Orders.new()._settle_on(order, _ana, _world, Pushback.REFUSE)
	assert_eq([_ana.reserved, _ana.order], [{}, {}])


func test_eating_and_going_to_bed_let_go_of_a_reservation() -> void:
	_stock("wood", 2)
	_stock("food", 9)
	_world.stores.reserve(_ana, STORE, "wood", 1, _world)
	_ana.set_need("hunger", 1.0)
	_world.step()
	assert_eq([_ana.activity, _ana.reserved["item"]], ["eat", "food"], "it's food they hold now")
	while _world.tick < BEDTIME - 1:
		_world.step()
	_tom.activity = "idle"
	_world.stores.reserve(_tom, STORE, "wood", 1, _world)
	_world.step()
	assert_eq([_tom.activity, _tom.reserved], ["sleep", {}])


func test_a_save_keeps_goods_and_reservations() -> void:
	_stock("wood", 4)
	_world.stores.make(_tom, "stone", 2)
	_world.stores.use(_tom, "stone", 1)
	_world.stores.reserve(_ana, STORE, "wood", 3, _world)
	var store := SaveStore.new(DIR)
	assert_true(store.write(_world), store.error)
	var loaded := NewWorld.create(Content.load_object("config", "world"))
	assert_eq(loaded.restore(store.read(store.path_for(_world.world_id))), "")
	for id in _world.entities:
		assert_eq_deep(loaded.entities[id].save_state(), _world.entities[id].save_state())
	assert_eq(loaded.stores.save_rows(), [["stone", 2, 1], ["wood", 4, 0]])
	assert_eq(loaded.stores.available(STORE, "wood", loaded), 1)


func test_clients_and_thoughts_get_the_counts() -> void:
	var speed := Speed.new({"idle": 15, "normal": 5, "fast": 0.8})
	assert_eq(Messages.snapshot(_world, speed)["stores"], {STORE: {}})
	assert_eq(Messages.snapshot(_world, speed)["resources"], _left_to_gather())
	assert_eq(_world.stores.totals(_world), {})
	_stock("wood", 4)
	_world.stores.make(_tom, "wood", 2)
	assert_eq(Messages.snapshot(_world, speed)["stores"], {STORE: {"wood": 4}})
	assert_eq(_world.stores.totals(_world), {"wood": 4}, "only what's in stores")
	for place: Dictionary in Messages.world_static(_world)["places"]:
		assert_does_not_have(place, "stock")
		assert_does_not_have(place, "stores")


func test_both_detail_levels_let_go_on_the_same_tick() -> void:
	var states := []
	for light: bool in [false, true]:
		before_each()
		_stock("wood", 8)
		_world.set_light(light)
		var seen := []
		for i in 1440:
			if i % 45 == 0:
				for villager: Villager in _world.entities_of("villager"):
					_world.stores.reserve(villager, STORE, "wood", 1, _world)
			_world.step()
			for villager: Villager in _world.entities_of("villager"):
				_world.stores.take(villager, _world)
				if i % 7 == 0:
					_world.stores.put(villager, "wood", 1, _world)
				seen.append([villager.reserved, villager.carrying.duplicate()])
		states.append(seen)
	assert_true(states[0] == states[1], "the same on every tick")
