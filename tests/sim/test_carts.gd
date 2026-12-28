extends "board_test.gd"
## The hand cart that Mira's covered path begins with (#709): one villager at a time carries twice
## as much with it.

const Items := preload("res://items.gd")
const Looks := preload("res://looks.gd")
const Place := preload("res://place.gd")
const VillageNeeds := preload("res://village_needs.gd")

const STONE := "stone"
const DIR := "user://test_carts"

var _shelter: Place


## Beside the food store, and a quarry that's far enough from there.
func before_each() -> void:
	super()
	var store: Place = _world.entities["food_store"]
	var site := Construction.find_site("cart_shelter", store, _world)
	_shelter = Construction.begin("cart_shelter", site, _world)
	_shelter.finish(Construction.kind("cart_shelter")["place"])


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func _quarry() -> Place:
	return _world.entities["quarry_1"]


## Somebody at the food store who is told to gather stone.
func _sent(id: String) -> Villager:
	var villager := _villager(id)
	assert_true(villager.walk_to("food_store", _world))
	var is_there := func() -> bool:
		return villager.place == "food_store" and not villager.is_walking()
	assert_true(_step_until(is_there, 60))
	var order := {"scope": {"villagers": [id]}, "action": "gather", "target": "quarry_1"}
	assert_eq(Orders.new().hand_out(order, _world), "")
	return villager


func _total(item: String) -> int:
	var total: int = _world.stores.totals(_world).get(item, 0)
	for villager: Villager in _world.entities_of("villager"):
		total += villager.carrying.get(item, 0)
	return total


func _step_until(is_done: Callable, minutes := DAY) -> bool:
	for i in minutes:
		if is_done.call():
			return true
		_world.step()
	return is_done.call()


func test_who_sets_off_beside_it_takes_it_and_carries_twice_as_much() -> void:
	var tom := _sent("tom")
	assert_true(_world.carts.has_one(tom))
	assert_eq(_world.carts.load_of(tom, STONE, _world), 2 * Items.carry(STONE))
	assert_true(Looks.now(tom, _world).get("cart", false), "one sees it")
	var most := [0]
	var is_home := func() -> bool:
		most[0] = maxi(most[0], tom.carrying.get(STONE, 0))
		return most[0] > 0 and tom.carrying.is_empty()
	assert_true(_step_until(is_home))
	assert_eq(most[0], 2 * Items.carry(STONE))


func test_it_is_back_the_moment_they_unload() -> void:
	var tom := _sent("tom")
	assert_true(_world.carts.has_one(tom))
	tom.position = _world.spots_at("food_store")[0]
	tom.place = "food_store"
	_world.stores.make(tom, STONE, 3)
	_world.stores.put(tom, STONE, 2, _world)
	assert_true(_world.carts.has_one(tom), "there's one left on it")
	_world.stores.put(tom, STONE, 1, _world)
	assert_false(_world.carts.has_one(tom))


func test_two_never_have_it_at_once() -> void:
	var tom := _sent("tom")
	var mira := _sent("mira")
	for i in 600:
		_world.step()
		assert_lt(_world.carts.in_use.size(), 2)
		if _world.carts.has_one(tom) and _world.carts.has_one(mira):
			fail_test("both have it")
			return


func test_near_or_far_away_from_it_they_go_without() -> void:
	var tom := _villager("tom")
	tom.position = _shelter.position
	_world.carts.take(tom, _world.entities["food_store"], _world)
	assert_false(_world.carts.has_one(tom), "it's just next door")
	tom.position = _quarry().position
	_world.carts.take(tom, _world.entities["well"], _world)
	assert_false(_world.carts.has_one(tom), "nobody goes to get it")


func test_who_is_interrupted_keeps_the_load_and_the_cart_until_they_unload() -> void:
	var tom := _sent("tom")
	var wood := _total(STONE)
	assert_true(_step_until(func() -> bool: return tom.carrying.get(STONE, 0) > Items.carry(STONE)))
	var in_hands: int = tom.carrying[STONE]
	tom.order = {}
	tom.activity = "idle"
	_world.carts.step(_world)
	assert_true(_world.carts.has_one(tom), "it doesn't vanish at the quarry")
	assert_eq(tom.carrying[STONE], in_hands)
	assert_gte(_total(STONE), wood + in_hands, "nothing is lost")
	tom.activity = "sleep"
	_world.carts.step(_world)
	assert_eq(_world.carts.in_use, {}, "by the morning it's back")
	assert_eq(tom.carrying[STONE], in_hands)


func test_it_is_free_when_they_come_by_with_empty_hands() -> void:
	var tom := _sent("tom")
	assert_true(_step_until(func() -> bool: return _world.carts.has_one(tom), 5))
	tom.order = {}
	tom.activity = "idle"
	tom.position = _quarry().position
	_world.carts.step(_world)
	assert_true(_world.carts.has_one(tom))
	tom.position = _shelter.position
	_world.carts.step(_world)
	assert_false(_world.carts.has_one(tom))


func test_a_save_on_the_way_loads_the_same() -> void:
	var tom := _sent("tom")
	assert_true(_step_until(func() -> bool: return tom.carrying.get(STONE, 0) > 0))
	var store := SaveStore.new(DIR)
	assert_true(store.write(_world), store.error)
	var saved := store.read(store.path_for(_world.world_id))
	var loaded := NewWorld.create(Content.load_object("config", "world"))
	assert_eq(loaded.restore(saved), "")
	assert_eq(loaded.carts.in_use, _world.carts.in_use)
	assert_true(loaded.carts.has_one(loaded.entities["tom"]))
	saved.erase("carts")
	assert_eq(loaded.restore(saved), "")
	assert_eq(loaded.carts.in_use, {}, "an older save")


func test_only_for_goods_that_come_back_to_it() -> void:
	var tom := _villager("tom")
	tom.position = _shelter.position
	var store := Construction.begin("storehouse", _quarry().position + Vector2(9, 9), _world)
	store.finish(Construction.kind("storehouse")["place"])
	_world.carts.take(tom, _quarry(), _world)
	assert_false(_world.carts.has_one(tom), "the stones go to the store at the quarry")


func test_a_village_wants_one_when_they_carry_things_a_long_way() -> void:
	_world.remove_place(_shelter)
	var wants := func() -> Array:
		return VillageNeeds.find(["cart_shelter", "storehouse"], _world).map(
			func(need: Dictionary) -> String: return need["building"]
		)
	_world.stores._change(_world.entities["food_store"].stock, "food", -40)
	assert_eq(wants.call(), [], "nothing piles up")
	_world.wilds.clear(_world.entities["food_store"].position, 45.0)  # the near ones are felled
	_world.wilds.harvest.recount(_world)
	_stock("wood", 156)
	assert_eq(wants.call(), ["cart_shelter"], "before a second store")
	var need: Dictionary = VillageNeeds.find(["cart_shelter"], _world)[0]
	assert_string_ends_with(need["line"], "is a long walk from the forest, and there's no cart")
	assert_eq(need["near"].id, "food_store")
	Construction.begin("cart_shelter", Vector2(25, 25), _world)
	assert_eq(wants.call(), [], "one is enough, and nobody builds a store beside trees that go")
	_stock("clay", 300)
	assert_eq(wants.call(), ["storehouse"], "beside a clay pit that stays")
	var store: Dictionary = VillageNeeds.find(["storehouse"], _world)[0]
	assert_string_ends_with(store["line"], "is a long walk from the clay pit")
