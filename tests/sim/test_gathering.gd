extends GutTest
## The gather order (#190): work at a place, carry a load to the store, again.

const Content := preload("res://content.gd")
const Items := preload("res://items.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Orders := preload("res://orders.gd")
const Place := preload("res://place.gd")
const SaveStore := preload("res://save_store.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DIR := "user://gut_gathering_saves"
const BEDTIME := 16 * 60
const NOON := 6 * 60

var _world: World
var _tom: Villager
var _quarry: Place
var _load: int
var _unit: int


func before_each() -> void:
	_world = _new_world()
	_find_things()


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func _new_world(walk_speed := 0.0) -> World:
	var config := Content.load_object("config", "world").duplicate(true)
	config["cold"]["on"] = false  # fires would burn the wood counted here
	config["starting_stock"] = {}
	if walk_speed > 0.0:
		config["walk_speed"] = walk_speed
	var world := NewWorld.create(config)
	assert_eq(NewWorld.populate(world), "")
	return world


func _find_things() -> void:
	_tom = _world.entities["tom"]
	_quarry = _world.entities["quarry_1"]
	_load = Items.carry("stone")
	_unit = int(_quarry.resource["minutes_per_unit"])


func _gather(who := ["tom"], until := 0, target := "quarry_1") -> String:
	var order := {"scope": {"villagers": who}, "action": "gather", "target": target}
	if until > 0:
		order["until_tick"] = float(until)  # as JSON has it
	return Orders.new().hand_out(order, _world)


## At most a game day. Returns how many ticks it took.
func _run_until(done: Callable) -> int:
	for i in 1440:
		if done.call():
			return i
		_world.step()
	fail_test("never happened")
	return -1


func _keep_well(villager: Villager) -> void:
	for need: String in villager.needs:
		villager.set_need(need, 100.0)


func _is_done() -> bool:
	return _tom.order.is_empty()


func _is_working() -> bool:
	return "work_until" in _tom.order


func _in_store(item := "stone") -> int:
	return _world.entities["food_store"].stock.get(item, 0)


func _limit(amount: int, regrow := 0.0) -> void:
	_world.overuse.is_on = false  # test_overuse.gd has that
	var content := Content.load_object("places", "quarry_1")
	content["resource"].merge({"amount": float(amount), "regrow_per_day": regrow}, true)
	_quarry.setup(content)


func test_one_load_ends_up_in_the_store() -> void:
	assert_eq(_gather(), "")
	assert_eq(Messages.activity_text(_tom, _world), "going to the quarry (ordered)")
	_run_until(_is_working)
	assert_eq(_tom.place, "quarry_1")
	assert_eq(Messages.activity_text(_tom, _world), "gathering stone at the quarry (ordered)")
	var worked := _run_until(_tom.is_walking)
	assert_eq(worked, _load * _unit)
	assert_eq(_tom.carrying, {"stone": _load})
	assert_eq(
		Messages.activity_text(_tom, _world),
		"carrying %s to the food store (ordered)" % Items.count_text("stone", _load)
	)
	_run_until(_is_done)
	assert_eq([_tom.place, _tom.carrying, _in_store()], ["food_store", {}, _load])
	assert_eq(_world.stores.save_rows(), [["stone", _load, 0]])


func test_the_quarry_gives_stone() -> void:
	assert_eq(_gather(["tom"], 0, "quarry_1"), "")
	_run_until(_is_done)
	assert_eq(_in_store("stone"), Items.carry("stone"))


func test_with_an_end_time_they_go_on_and_bring_in_what_they_have() -> void:
	assert_eq(_gather(["tom", "ana"], NOON), "")
	_keep_well(_tom)
	_keep_well(_world.entities["ana"])
	_run_until(func() -> bool: return _world.tick == NOON)
	assert_gt(_in_store(), 2 * _load, "more than a load each")
	assert_false(_tom.order.is_empty())
	_run_until(_is_done)
	assert_between(_world.tick, NOON, NOON + 5)
	assert_eq(_tom.carrying, {}, "the last load may be a small one")
	var held := 0  # by woodcutters at work
	for villager: Villager in _world.entities_of("villager"):
		held += villager.carrying.get("stone", 0)
	assert_eq(_world.stores.made["stone"], _in_store() + held)


func test_bed_ends_it_and_they_keep_what_they_have() -> void:
	while _world.tick < BEDTIME - 3 * _unit:
		_world.step()
	assert_eq(_gather(["tom"], 3 * 1440), "")
	while _world.tick < BEDTIME - 1:
		_keep_well(_tom)
		_world.step()
	assert_true(_is_working())
	_world.step()
	assert_eq([_tom.order, _tom.activity], [{}, "sleep"])
	assert_gt(_tom.carrying["stone"], 0)


func test_an_urgent_need_ends_it_and_they_keep_what_they_have() -> void:
	assert_eq(_gather(["tom"], NOON), "")
	_run_until(func() -> bool: return not _tom.carrying.is_empty())
	_world.entities["food_store"].stock["food"] = 5
	_tom.set_need("hunger", 5.0)
	_world.step()
	assert_eq([_tom.order, _tom.activity, _tom.carrying], [{}, "eat", {"stone": 1}])


func test_a_newer_order_ends_it_and_the_next_one_goes_on_with_the_load() -> void:
	_gather()
	_run_until(func() -> bool: return _tom.carrying.get("stone", 0) == 2)
	var order := {"scope": {"all": true}, "action": "go_to", "target": "well"}
	assert_eq(Orders.new().hand_out(order, _world), "")
	assert_does_not_have(_tom.order, "work_until")
	_run_until(_is_done)
	assert_eq(_tom.carrying, {"stone": 2})
	_gather()
	_run_until(_is_working)
	assert_eq(_run_until(_tom.is_walking), (_load - 2) * _unit)
	_run_until(_is_done)
	assert_eq(_in_store(), _load)


func test_other_goods_are_put_away_first() -> void:
	_world.stores.make(_tom, "stone", 1)
	_gather()
	_run_until(_is_done)
	assert_eq([_in_store("stone"), _in_store(), _tom.carrying], [1, _load, {}])


func test_it_stops_when_there_is_nothing_left() -> void:
	_limit(3)
	assert_eq(_gather(["tom", "ana"], NOON), "")
	_keep_well(_tom)
	_keep_well(_world.entities["ana"])
	_run_until(func() -> bool: return _is_done() and _world.entities["ana"].order.is_empty())
	assert_lt(_world.tick, NOON)
	assert_eq([_in_store(), _world.stores.made["stone"], _quarry.left], [3, 3, 0.0])
	assert_string_contains(_gather(), "nothing left to gather")
	var gather := {}
	for entry: Dictionary in Orders.new().menu(_world):
		if entry["id"] == "gather":
			gather = entry
	var targets: Array = gather["targets"].map(
		func(target: Dictionary) -> String: return target["id"]
	)
	assert_does_not_have(targets, "quarry_1")
	assert_has(targets, "quarry_1")


func test_it_grows_back_once_a_day_up_to_the_amount() -> void:
	_limit(3, 0.75)
	_world.routine = null  # so nobody comes to gather
	for i in 3:
		assert_true(_quarry.take_one())
	assert_false(_quarry.take_one())
	var seen := []
	for day in 5:
		for i in 1440:
			_world.step()
		seen.append(_quarry.left)
	assert_eq(seen, [0.75, 1.5, 2.25, 3.0, 3.0])


func test_what_cannot_be_ordered() -> void:
	assert_string_contains(_gather(["tom"], 0, "well"), "nothing to gather at")
	_world.entities["food_store"].is_store = false
	assert_string_contains(_gather(), "no store")
	assert_eq(_tom.order, {})


func test_a_save_in_the_middle_goes_on_the_same() -> void:
	_limit(100, 2.5)
	_gather(["tom"], NOON)
	_run_until(func() -> bool: return _tom.carrying.get("stone", 0) == 2)
	var store := SaveStore.new(DIR)
	assert_true(store.write(_world), store.error)
	var same := Content.load_object("config", "world").duplicate(true)
	same["cold"]["on"] = false
	var loaded := NewWorld.create(same)
	assert_eq(loaded.restore(store.read(store.path_for(_world.world_id))), "")
	for i in 1500:
		if i % 100 == 0:
			for id in _world.entities:
				assert_eq_deep(loaded.entities[id].save_state(), _world.entities[id].save_state())
		_world.step()
		loaded.step()


func test_the_same_on_every_tick_at_both_detail_levels() -> void:
	var seen := []
	for light: bool in [false, true]:
		_world = _new_world(1.7)
		_find_things()
		_limit(40, 5.0)
		_world.set_light(light)
		var states := []
		for i in 2 * 1440:
			if i % 1440 == 100:
				assert_eq(_gather(["tom", "ana", "mira"], _world.tick + 500), "")
			if i % 1440 == 700:
				_gather(["jory"], 0, "quarry_1")
			_world.step()
			for villager: Villager in _world.entities_of("villager"):
				states.append(
					[
						villager.carrying.duplicate(),
						villager.order.duplicate(),
						villager.place,
						villager.activity
					]
				)
			states.append([_quarry.left, _in_store(), _in_store("stone")])
		assert_gt(_in_store(), 10)
		assert_gt(_in_store("stone"), 0)
		seen.append(states)
	assert_true(seen[0] == seen[1], "the same on every tick")
