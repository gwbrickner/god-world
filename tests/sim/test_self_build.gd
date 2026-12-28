extends GutTest
## Villagers who build what they need, and the god's say in it (decision 0043).

const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Orders := preload("res://orders.gd")
const Place := preload("res://place.gd")
const SaveStore := preload("res://save_store.gd")
const VillageNeeds := preload("res://village_needs.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const DIR := "user://gut_self_build_saves"

var _config: Dictionary
var _world: World


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_config["births"]["max_villagers"] = 0
	_world = _new_world()


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func test_they_start_what_they_need_one_a_morning_and_two_at_once() -> void:
	_give({"wood": 200, "stone": 60})
	_start()
	assert_eq(_sites(), ["field_1"], "food comes first")
	var site: Place = _world.entities["field_1"]
	assert_between(site.position.distance_to(_world.entities["well"].position), 20.0, 40.0)
	assert_true(Construction.describe(site, _world)["self_started"])
	assert_has(_world.chronicle.lines_since(-1, 9), "The Holts started a field")
	_start()
	assert_eq(_sites(), ["field_1", "house_1"], "one of each kind at a time")
	_start()
	assert_eq(_sites().size(), 2)


func test_what_the_god_ordered_comes_first() -> void:
	_give({"wood": 200, "stone": 60})
	_start()
	_order("build", "workshop")
	_start()
	assert_eq(_sites(), ["workshop_1", "field_1"], "nobody starts anything until his is done")
	var ordered := Construction.describe(_world.entities["workshop_1"], _world)
	assert_does_not_have(ordered, "self_started")
	var field: Place = _world.entities["field_1"]
	var workshop: Place = _world.entities["workshop_1"]
	assert_eq(Construction._fetchable(field, {"wood": 10}, _world), [], "the wood is for his")
	assert_eq(Construction._fetchable(workshop, {"wood": 30}, _world), ["wood"])
	workshop.project["delivered"] = {"wood": 30}
	assert_eq(Construction._fetchable(field, {"wood": 10}, _world), ["wood"], "he has enough")


func test_a_building_of_his_that_can_never_be_finished_does_not_stop_them_for_good() -> void:
	_order("build", "workshop")  # wood, stone and clay
	for place: Place in _world.entities_of("place"):
		if place.resource.get("item") == "clay":
			place.resource = {}
	_world.entities["workshop_1"].project["delivered"] = {"wood": 30, "stone": 15}
	_world.entities["workshop_1"].project["minutes"] = 1.0
	_give({"wood": 100, "stone": 60})
	assert_false(Construction.has_material(_world.entities["workshop_1"], _world))
	_start()
	assert_eq(_sites(), ["workshop_1"], "they wait for it at first")
	_world._tick += DAY
	_start()
	assert_eq(_sites(), ["workshop_1"])
	_world._tick += DAY
	_start()
	assert_eq(_sites(), ["workshop_1", "field_1"], "a field needs no clay")
	_give({"clay": 10})
	_start()
	assert_eq(_sites().size(), 2, "and now his goes on")
	var copy := Place.new()
	_world._tick += DAY
	_world.entities["workshop_1"].project["waits_since"] = 1440
	copy.load_state(
		JSON.parse_string(
			JSON.stringify(_world.entities["workshop_1"].save_state(), "", true, true)
		)
	)
	assert_eq(copy.save_state(), _world.entities["workshop_1"].save_state())


func test_they_start_only_what_they_can_afford() -> void:
	_world.wilds.clear(Vector2.ZERO, 45.0)  # no trees on the plots, so no wood from them
	assert_true(_world.self_build._can_afford("field", _world), "a day's wood is enough")
	assert_false(_world.self_build._can_afford("house", _world))
	_give({"wood": 30})
	assert_true(_world.self_build._can_afford("house", _world))
	_start()
	assert_eq(_sites(), ["field_1"])
	assert_false(_world.self_build._can_afford("house", _world), "the field gets some of that wood")


func test_tools_come_before_their_own_buildings_and_not_before_his() -> void:
	_world.wilds.clear(Vector2.ZERO, 45.0)  # no trees on the plots, so no wood from them
	_give({"wood": 4, "stone": 2})
	_start()
	var field: Place = _world.entities["field_1"]
	assert_eq(Construction._fetchable(field, {"wood": 10}, _world), ["wood"], "nowhere to make any")
	Construction.begin("workshop", Vector2(-14, -20), _world).finish(
		Construction.kind("workshop")["place"]
	)
	assert_eq(Construction._fetchable(field, {"wood": 10}, _world), [])
	var jobs: RefCounted = _world.routine.work._jobs
	assert_eq(jobs._lowest_item("toolmaker", {}, _world), "tool")
	_order("build", "house")
	assert_eq(jobs._lowest_item("toolmaker", {}, _world), "", "his house needs all the wood")


func test_nobody_is_called_to_a_site_that_waits_for_material() -> void:
	_order("build", "workshop")
	var jobs: RefCounted = _world.routine.work._jobs
	var workers := _world.entities_of("villager").filter(_world.routine.work.is_worker)
	assert_eq(jobs._builders_needed(workers, _world), 0, "it lacks wood, so the woodcutter cuts")
	_give({"wood": 5})
	assert_eq(jobs._builders_needed(workers, _world), 2)


func test_they_start_in_the_morning_and_finish_it() -> void:
	for i in 4 * DAY:
		_world.step()
	assert_true(_world.entities["field_1"].is_built())
	assert_gt(_world.entities_of("place").size(), 16)


func test_what_is_beyond_them_is_for_the_board() -> void:
	var self_build: Object = _world.self_build
	assert_true(self_build.is_theirs("house", _world))
	self_build._max_cost = 49.0
	assert_false(self_build.is_theirs("house", _world), "too much")
	assert_true(self_build.is_theirs("storehouse", _world))
	assert_eq(_offered(), ["house", "workshop"])
	assert_false(self_build.is_theirs("bakery", _world), "nobody knows how")
	for place: Place in _world.entities_of("place"):
		if place.resource.get("item") == "stone":
			place.resource = {}
	assert_false(self_build.is_theirs("storehouse", _world), "no stone anywhere")
	_world.stores._change(_world.entities["food_store"].stock, "stone", 10)
	assert_true(self_build.is_theirs("storehouse", _world))


func test_a_couple_with_no_room_gets_a_house() -> void:
	_world.relationships.set_stage("mira", "tom", "")
	_world.relationships.set_stage("ana", "tom", "married")
	_world.requests.ask_for_house(_world.entities["ana"], _world.entities["tom"], _world)
	assert_eq(_world.requests.board, [], "they can build one")
	assert_string_ends_with(
		VillageNeeds.lines(["house"], _world)[0], "are married, and no house has room for them both"
	)
	_world.self_build.is_on = false
	_world.requests.ask_for_house(_world.entities["ana"], _world.entities["tom"], _world)
	assert_eq(_world.requests.board.size(), 1)


func test_the_god_can_stop_a_building() -> void:
	_start()
	var at_it := false
	for i in 3 * DAY:
		_world.step()
		var site := _world.entities["field_1"] as Place
		at_it = _there(site).size() > 0 and site.project["minutes"] > 60.0
		if at_it:
			break
	assert_true(at_it)
	var before: Dictionary = _count_goods()
	assert_eq(_order("cancel_building", "field_1"), "")
	assert_does_not_have(_world.entities, "field_1")
	assert_eq(_count_goods(), before, "nothing is lost for the books")
	for villager: Villager in _world.entities_of("villager"):
		assert_ne(villager.task.get("target"), "field_1")
		assert_ne(villager.place, "field_1")
		assert_ne(villager.destination, "field_1")
	assert_has(_world.chronicle.lines_since(-1, 9), "Work on the field was stopped")
	assert_eq(_order("cancel_building", "field_1"), "nobody is building that")
	assert_eq(_order("cancel_building", "well"), "nobody is building that")
	for i in DAY:
		_world.step()


func test_they_do_not_start_again_what_he_canceled() -> void:
	_give({"wood": 200, "stone": 60})
	_start()
	assert_eq(_order("cancel_building", "field_1"), "")
	_start()
	assert_eq(_sites(), ["house_1"], "something else is fine")
	assert_has(_offered(), "field", "and they may ask for it")
	var store := SaveStore.new(DIR)
	assert_true(store.write(_world), store.error)
	var copy := NewWorld.create(_config)
	assert_eq(copy.restore(store.read(store.path_for(_world.world_id))), "")
	assert_eq(copy.self_build.stopped, {"field": _world.tick + 10 * DAY})
	_world._tick += 9 * DAY
	assert_false(_world.self_build.is_theirs("field", _world))
	_world._tick += DAY
	assert_true(_world.self_build.is_theirs("field", _world), "after a season they do")


func test_the_god_can_stop_them_building_alone() -> void:
	assert_eq(_menu_ids().filter(_is_about_it), ["stop_self_building"])
	assert_eq(_order("stop_self_building", null), "")
	assert_false(_world.self_build.is_on)
	_start()
	assert_eq(_sites(), [])
	assert_has(_offered(), "field", "so they ask")
	assert_eq(_menu_ids().filter(_is_about_it), ["allow_self_building"])
	var store := SaveStore.new(DIR)
	assert_true(store.write(_world), store.error)
	var saved := store.read(store.path_for(_world.world_id))
	var copy := NewWorld.create(_config)
	assert_eq(copy.restore(saved), "")
	assert_false(copy.self_build.is_on)
	saved.erase("self_build_on")  # from before #302
	copy = NewWorld.create(_config)
	assert_eq(copy.restore(saved), "")
	assert_true(copy.self_build.is_on)
	assert_eq(_order("allow_self_building", null), "")
	_start()
	assert_eq(_sites(), ["field_1"])
	assert_has(_menu_ids(), "cancel_building")


func _new_world() -> World:
	var world := NewWorld.create(_config)
	assert_eq(NewWorld.populate(world), "")
	return world


func _start() -> void:
	_world.self_build._start_one(_world)


func _sites() -> Array:
	return Construction.sites(_world).map(func(site: Place) -> String: return site.id)


func _there(site: Place) -> Array:
	return _world.entities_of("villager").filter(
		func(villager: Villager) -> bool:
			return not villager.is_walking() and villager.place == site.id
	)


func _count_goods() -> Dictionary:
	var left := {}
	for item: String in _world.stores.made:
		left[item] = _world.stores.made[item] - _world.stores.used.get(item, 0)
	for item: String in left:
		var held: int = _world.stores.totals(_world).get(item, 0)
		for villager: Villager in _world.entities_of("villager"):
			held += villager.carrying.get(item, 0)
		for site: Place in Construction.sites(_world):
			left[item] += site.project["delivered"].get(item, 0)
		assert_gte(held, 0)
	return left


func _order(action: String, target: Variant) -> String:
	var order := {"scope": {"all": true}, "action": action, "target": target}
	return Orders.new().hand_out(order, _world)


func _menu_ids() -> Array:
	return Orders.new().menu(_world).map(func(kind: Dictionary) -> String: return kind["id"])


func _is_about_it(id: String) -> bool:
	return id.ends_with("self_building")


func _offered() -> Array:
	var tom: Villager = _world.entities["tom"]
	var menu := Construction.menu_entry({"id": "build", "hint": ""}, _world)
	return _world.requests._buildings_for(tom, menu, _world).map(
		func(target: Dictionary) -> String: return target["id"]
	)


func _give(goods: Dictionary) -> void:
	for item: String in goods:
		for counts: Dictionary in [_world.entities["food_store"].stock, _world.stores.made]:
			counts[item] = counts.get(item, 0) + goods[item]
