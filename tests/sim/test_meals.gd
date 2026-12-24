extends GutTest
## Eating food from the stores, and foraging when there is none (decision 0028).

const Content := preload("res://content.gd")
const Items := preload("res://items.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const NOON := 6 * 60

var _world: World
var _store: Place
var _elsie: Villager  # a child, so work doesn't get in the way
var _config: Dictionary


func before_each() -> void:
	_config = Content.load_object("config", "world")
	_config["starting_stock"] = {}
	_world = _new_world()
	_find_things()


func _new_world() -> World:
	var world := NewWorld.create(_config)
	assert_eq(NewWorld.populate(world), "")
	return world


func _find_things() -> void:
	_store = _world.entities["food_store"]
	_elsie = _world.entities["elsie"]


func _stock(count: int) -> void:
	_store.stock["food"] = count
	_world.stores.made["food"] = count


func _hungry(villager: Villager, hunger: float) -> void:
	for other: Villager in _world.entities_of("villager"):
		other.set_need("hunger", 100.0)
	villager.set_need("hunger", hunger)


func _run_until(done: Callable) -> int:
	for i in DAY:
		if done.call():
			return i
		_world.step()
	fail_test("never happened")
	return -1


func _is_done_eating() -> bool:
	return _elsie.activity != "eat"


func test_a_meal_takes_food_from_the_store() -> void:
	_stock(10)
	_hungry(_elsie, 30.0)
	_world.step()
	assert_eq(_elsie.activity, "eat")
	assert_eq(_elsie.reserved["count"], 2, "70 missing, and one gives 40")
	assert_eq(_store.stock["food"], 10)
	_run_until(func() -> bool: return _elsie.doing() == "eat")
	_run_until(_is_done_eating)
	assert_eq(_store.stock["food"], 8)
	assert_eq(_world.stores.used["food"], 2)
	assert_almost_eq(_elsie.needs["hunger"], 100.0, 1.0)
	assert_eq(_elsie.carrying, {})
	assert_between(_elsie.meal, 5.0, 12.0, "what's left of the second one")


func test_what_is_left_of_a_meal_comes_first_next_time() -> void:
	_stock(10)
	_elsie.meal = 35.0
	_hungry(_elsie, 48.0)
	_world.step()
	assert_eq(_elsie.reserved["count"], 1)
	_run_until(_is_done_eating)
	assert_eq(_store.stock["food"], 9)


func test_nobody_goes_to_a_store_for_food_that_is_spoken_for() -> void:
	_stock(1)
	_hungry(_elsie, 30.0)
	var hanne: Villager = _world.entities["hanne"]
	hanne.set_need("hunger", 30.0)
	_world.step()
	assert_eq([_elsie.activity, hanne.activity], ["eat", "forage"])


func test_with_empty_stores_they_forage_and_eat_what_they_find() -> void:
	_hungry(_elsie, 20.0)
	_world.step()
	assert_eq(_elsie.activity, "forage")
	assert_string_contains(Messages.activity_text(_elsie, _world), "going to the ")
	_run_until(func() -> bool: return not _elsie.is_walking())
	var spot: Place = _world.entities[_elsie.place]
	assert_eq(spot.resource["item"], "food")
	_world.step()
	assert_string_contains(Messages.activity_text(_elsie, _world), "gathering food at the ")
	var left := spot.left
	_run_until(func() -> bool: return _elsie.activity == "eat")
	assert_lt(spot.left, left)
	_run_until(func() -> bool: return _elsie.needs["hunger"] > 50.0)
	assert_eq(_elsie.place, spot.id, "never at the empty store")
	_run_until(func() -> bool: return _elsie.activity not in ["eat", "forage"])
	assert_eq(_elsie.task, {})


func test_with_no_food_anywhere_they_carry_on() -> void:
	for place: Place in _world.entities_of("place"):
		if place.has_some() and place.resource["item"] == "food":
			place.resource = {}
	_hungry(_elsie, 1.0)
	for i in 100:
		_world.step()
		assert_has(["wander", "idle", "talk"], _elsie.activity)


func test_a_worker_eats_the_food_in_their_hands() -> void:
	var tom: Villager = _world.entities["tom"]
	_hungry(tom, 40.0)
	_world.stores.make(tom, "food", 3)
	_world.step()
	assert_eq([tom.activity, tom.place], ["eat", "holt_house"])
	_run_until(func() -> bool: return tom.activity != "eat")
	assert_eq(tom.carrying, {"food": 1}, "the rest is still theirs to bring in")


func test_hunger_costs_trust_once_a_day_while_the_stores_are_empty() -> void:
	for place: Place in _world.entities_of("place"):
		place.resource = {}
	var step: float = _config["economy"]["hungry_trust_step"]
	var before := _elsie.trust
	for day in 3:
		for i in DAY:
			_elsie.set_need("hunger", 5.0)
			_world.step()
	# From 06:00 on the first day to 06:00 on the fourth.
	assert_almost_eq(_elsie.trust, before - 4 * step, 0.0001)


func test_waking_up_hungry_costs_no_trust_when_there_is_food() -> void:
	_stock(50)
	var before := _elsie.trust
	_elsie.set_need("hunger", 5.0)
	_world.step()
	assert_eq(_elsie.trust, before)


func test_very_hungry_villagers_work_slower() -> void:
	for place: Place in _world.entities_of("place"):
		if place.id != "quarry_1":
			place.resource = {}
	var tom: Villager = _world.entities["tom"]
	var minutes := []
	for hunger: float in [80.0, 5.0]:
		_run_until(func() -> bool: return "work_until" in tom.task and tom.place == "quarry_1")
		tom.set_need("hunger", hunger)
		tom.task.erase("work_until")
		_world.step()
		minutes.append(tom.task["work_until"] - _world.tick)
	assert_eq(minutes, [20, 40])


func test_a_new_world_starts_with_food() -> void:
	_config = Content.load_object("config", "world")
	var world := _new_world()
	assert_eq(world.stores.totals(world), {"food": 90})
	assert_eq(world.stores.made, {"food": 90})


func test_days_with_and_without_stock_are_the_same_at_both_detail_levels() -> void:
	_config = Content.load_object("config", "world")
	_config["walk_speed"] = 3.3
	var full := _new_world()
	var light := _new_world()
	light.world_id = full.world_id  # chance goes by it
	light.set_light(true)
	# With the food gone on the second day, so that they forage too.
	for i in 3 * DAY:
		if i == DAY + 100:
			for world: World in [full, light]:
				world.stores.used["food"] = (
					world.stores.used["food"] + world.entities["food_store"].stock.get("food", 0)
				)
				world.entities["food_store"].stock.erase("food")
		full.step()
		light.step()
		for villager: Villager in full.entities_of("villager"):
			var other: Villager = light.entities[villager.id]
			var one := [villager.activity, villager.needs, villager.meal, villager.carrying]
			if one != [other.activity, other.needs, other.meal, other.carrying]:
				fail_test("%s differs at tick %d" % [villager.id, full.tick])
				return
	assert_gt(full.stores.totals(full)["food"], 0)
	for villager: Villager in full.entities_of("villager"):
		assert_gt(villager.needs["hunger"], 5.0, villager.id)
