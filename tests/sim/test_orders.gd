extends GutTest
## Villagers carrying out the god's orders (decision 0020).

const Content := preload("res://content.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Orders := preload("res://orders.gd")
const SaveStore := preload("res://save_store.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DIR := "user://gut_order_saves"
const HOUR := 60
const BEDTIME := 16 * HOUR  # the tick at 22:00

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


func test_the_menu_lists_every_order_with_its_targets() -> void:
	var menu := _orders.menu(_world)
	assert_eq(
		menu.map(func(e: Dictionary) -> String: return e["id"]),
		[
			"any_work",
			"build",
			"carry_on",
			"forbid_match",
			"gather",
			"go_home",
			"go_to",
			"stop_self_building",
			"work_as",
		]
	)
	var spots: Array = menu[4]["targets"].map(func(t: Dictionary) -> String: return t["id"])
	assert_has(spots, "forest_1")
	assert_has(spots, "quarry_1")
	assert_does_not_have(spots, "well")
	assert_false("targets" in menu[5])
	assert_eq(menu[6]["targets"].size(), _world.entities_of("place").size())
	assert_has(menu[8]["targets"], {"id": "toolmaker", "label": "toolmaker"})


func test_everyone_goes_to_the_well() -> void:
	_give("go_to", "well", [])
	for villager: Villager in _world.entities_of("villager"):
		assert_eq(villager.destination, "well")
		assert_eq(villager.activity, "go_to")
	var arrived := func(villager: Villager) -> bool: return villager.place == "well"
	_run(1)
	assert_false(_world.entities_of("villager").all(arrived), "15 m a minute, so not all yet")
	_run(1)
	assert_true(_world.entities_of("villager").all(arrived))


func test_an_order_ends_on_arrival_and_the_routine_takes_over() -> void:
	_slow_down()
	_give("go_to", "well")
	assert_true(_ana.is_walking())
	_run_to_arrival(_ana)
	assert_eq(_ana.place, "well")
	assert_eq(_ana.order, {})
	assert_has(["idle", "wander", "talk", "eat"], _ana.activity)


func test_hungry_villagers_go_off_to_eat_once_they_have_been_there() -> void:
	_slow_down()
	_ana.set_need("hunger", 20.0)
	_give("go_to", "well")
	_run_to_arrival(_ana)
	_run(1)
	assert_eq(_ana.activity, "eat")


func test_going_home() -> void:
	_give("go_to", "well")
	_run(2)
	_give("go_home")
	_run_to_arrival(_ana)
	assert_eq(_ana.place, _ana.house)


func test_a_timed_order_lasts_exactly_until_its_tick() -> void:
	_give("go_to", "well", ["ana"], 200)
	_run(199)
	assert_eq(_ana.place, "well")
	assert_eq(_ana.order["until_tick"], 200)
	_run(1)
	assert_eq(_ana.order, {})


func test_bedtime_ends_a_timed_order() -> void:
	_give("go_to", "well", ["ana"], BEDTIME + 5 * HOUR)
	for need: String in ["hunger", "rest", "social"]:
		_ana.set_need(need, 100.0)
	while _world.tick < BEDTIME - 1:
		_ana.set_need("hunger", 100.0)
		_ana.set_need("social", 100.0)
		_ana.set_need("rest", 100.0)
		_run(1)
	assert_eq(_ana.place, "well")
	_run(1)
	assert_eq(_ana.order, {})
	assert_eq(_ana.activity, "sleep")


func test_an_urgent_need_ends_a_timed_order() -> void:
	_give("go_to", "well", ["ana"], 10 * HOUR)
	_run(10)
	_ana.set_need("hunger", 16.0)
	_run(1)
	assert_ne(_ana.order, {}, "hungry, but not urgent yet")
	_ana.set_need("hunger", 14.0)
	_run(1)
	assert_eq(_ana.order, {})
	assert_eq(_ana.activity, "eat")


func test_an_order_at_night_is_still_carried_out() -> void:
	_slow_down()
	_run(BEDTIME + HOUR)
	assert_eq(_ana.activity, "sleep")
	_give("go_to", "well", ["ana"], BEDTIME + 3 * HOUR)
	var spot := _ana.standing_spot()
	for i in 200:
		if _ana.order.is_empty():
			break
		_run(1)
	assert_eq(_ana.position, spot, "she went")
	assert_eq(_ana.activity, "sleep", "and then back to bed")
	assert_eq(_ana.destination, _ana.house)


func test_a_newer_order_replaces_the_older_one() -> void:
	_slow_down()
	_give("go_to", "well", ["ana"], 500)
	_run(3)
	_give("go_to", "food_store")
	assert_eq(_ana.order, {"id": "go_to", "target": "food_store", "until_tick": 0})
	_run_to_arrival(_ana)
	assert_eq(_ana.place, "food_store")


func test_carry_on_cancels_an_order() -> void:
	_give("go_to", "well", ["ana"], 500)
	_run(5)
	_give("carry_on", null, [])
	assert_eq(_ana.order, {})
	_run(1)
	assert_has(["idle", "wander", "talk", "eat"], _ana.activity)


func test_carry_on_leaves_villagers_without_an_order_alone() -> void:
	_run(5 * HOUR)
	var before := _state(_world)
	_give("carry_on", null, [])
	assert_eq(_state(_world), before)


func test_an_order_ends_a_talk_for_both() -> void:
	var tom: Villager = _world.entities["tom"]
	_ana.start_talking(tom, 100)
	tom.start_talking(_ana, 100)
	_give("go_to", "well")
	assert_eq(_ana.talk_partner, "")
	assert_eq(tom.talk_partner, "")
	assert_eq(tom.activity, "idle")
	assert_eq(_ana.activity, "go_to")


func test_bad_orders_are_dropped_with_a_reason() -> void:
	_run(10)
	var before := _state(_world)
	var cases := {
		"no order called fly": _order("fly"),
		"needs a place": _order("go_to", "moon"),
		"go_to needs a place": _order("go_to", "tom"),
		"go_to needs a place to": _order("go_to"),
		"takes no target": _order("go_home", "well"),
		"can't have an end time": _order("carry_on", null, ["ana"], 500),
		"already passed": _order("go_to", "well", ["ana"], 10),
		"nobody here is called bob": _order("go_to", "well", ["ana", "bob"]),
		"nobody here is called well": _order("go_to", "food_store", ["well"]),
	}
	for expected: String in cases:
		assert_string_contains(_orders.hand_out(cases[expected], _world), expected)
	assert_eq(_state(_world), before, "nobody moved")
