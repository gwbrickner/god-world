extends "board_test.gd"
## People take from single things that grow anywhere (#727), and "the forest" is only a name.

const Gathering := preload("res://gathering.gd")
const Items := preload("res://items.gd")
const OldForests := preload("res://old_forests.gd")
const Place := preload("res://place.gd")
const Wilds := preload("res://wilds.gd")
const WildPlanting := preload("res://wild_planting.gd")

var _wilds: Wilds


func before_each() -> void:
	super()
	_wilds = _world.wilds


func _told(id: String, target: String) -> Villager:
	var order := {"scope": {"villagers": [id]}, "action": "gather", "target": target}
	assert_eq(Orders.new().hand_out(order, _world), "")
	return _villager(id)


func _step_until(is_done: Callable, minutes := DAY) -> bool:
	for i in minutes:
		if is_done.call():
			return true
		_world.step()
	return is_done.call()


func _count(kind: String) -> int:
	return (
		_wilds
		. things
		. keys()
		. filter(func(n: int) -> bool: return _wilds.kind_of(n)["id"] == kind)
		. size()
	)


func test_a_tree_falls_and_its_logs_are_carried_home() -> void:
	var wood: int = _world.stores.made.get("wood", 0)
	var tom := _told("tom", "forest_1")
	assert_true(_step_until(func() -> bool: return tom.place == "forest_1", 60))
	var tree := tom.thing
	assert_true(_wilds.is_tree(tree))
	assert_almost_eq(tom.position.distance_to(_wilds.spot_of(tree)), Villager.AT_A_THING, 0.01)
	var spot := _wilds.spot_of(tree)
	assert_eq(_world.stores.made.get("wood", 0), wood, "nothing before it falls")
	assert_true(_step_until(func() -> bool: return tree not in _wilds.things))
	assert_eq(_count("stump"), 1)
	assert_eq(_wilds.spot_of(tom.thing), spot, "he goes on at its logs")
	var load := Items.carry("wood")
	assert_true(_step_until(func() -> bool: return tom.carrying.get("wood", 0) == load))
	assert_true(_step_until(func() -> bool: return tom.carrying.is_empty()))
	assert_gte(_world.stores.made["wood"], wood + load)


func test_from_bush_to_bush() -> void:
	_world._tick = 10 * DAY - 361
	assert_true(_step_until(func() -> bool: return _world.entities["berry_bushes"].has_some(), 5))
	_world._tick += 540  # nine in the morning
	var tom := _told("tom", "berry_bushes")
	var seen := {}
	for i in DAY:
		_world.step()
		if tom.place == "berry_bushes" and not tom.is_walking():
			seen[tom.thing] = true
			var far := tom.position.distance_to(_wilds.spot_of(tom.thing))
			if tom.thing in _wilds.things and far > 2.0:
				fail_test("%s metres from his bush" % far)
		if tom.order.is_empty():
			break
	assert_false(-1 in seen and seen.size() == 1)
	assert_gt(seen.size(), 0)


func test_what_they_have_is_brought_in_when_the_last_bush_is_empty() -> void:
	var tom := _villager("tom")
	var spot: Place = _world.entities["mushroom_glade"]
	assert_true(tom._walk_to_a_thing(spot, _world))
	assert_true(_step_until(func() -> bool: return not tom.is_walking(), 60))
	_world.stores.make(tom, "food", 2, "mushrooms")
	_wilds.remove(tom.thing, Wilds.PICKED)
	var task := {"id": "gather", "target": spot.id, "until_tick": 0}
	assert_true(Gathering.step(tom, task, true, false, _world))
	assert_eq(tom.destination, "food_store", "and not to the fire with it in his hands")


func test_nobody_fells_a_tree_that_nobody_needs() -> void:
	var tom := _villager("tom")
	var anywhere := func(_place: Place) -> bool: return true
	var work: RefCounted = _world.routine.work
	work._expect = {}
	assert_eq(work._task_for(["wood"], tom, _world, anywhere)["target"], "forest_1")
	_stock("wood", int(_world.stores.target("wood", _world) * 1.6))
	work._expect = {}
	assert_eq(work._task_for(["wood"], tom, _world, anywhere), {}, "there's plenty")


func test_a_stroll_can_lead_to_a_bare_bush() -> void:
	var tom := _villager("tom")
	assert_false(_world.entities["berry_bushes"].has_some(), "it's spring")
	assert_true(tom.walk_to("berry_bushes", _world))
	assert_true(_step_until(func() -> bool: return tom.place == "berry_bushes", 60))
	assert_eq(_wilds.kind_of(tom.thing)["id"], "berry_bush")


func test_the_big_ones_first() -> void:
	for number: int in _wilds.things.keys():
		_wilds.remove(number, Wilds.CLEARED)
	var young := _wilds.add("birch", Vector2(30, 0), 1, _world)
	var tall := _wilds.add("birch", Vector2(60, 0), 3, _world)
	var nearest := func(from: Vector2) -> int:
		return _wilds.harvest.nearest("tree", from, _villager("tom"), _world)
	assert_eq(nearest.call(Vector2(20, 0)), tall, "18 logs are worth 30 metres more")
	assert_eq(nearest.call(Vector2(29, 0)), young, "but not when one stands beside the other")


func test_whoever_fells_a_tree_plants_two_once_a_fifth_is_gone() -> void:
	var trees := func() -> int: return _wilds.things.keys().filter(_wilds.is_tree).size()
	var before: int = trees.call()
	assert_false(WildPlanting.plant_again(Vector2(60, 0), _world), "the forest is whole")
	_wilds.full = int(_wilds.full * 1.3)  # as if so much had been felled already
	assert_true(WildPlanting.plant_again(Vector2(60, 0), _world))
	assert_between(trees.call() - before, 1, 2, "as far as there's room")
	for i in 400:
		WildPlanting.plant_again(Vector2.from_angle(i) * (30.0 + i % 60), _world)
	assert_lt(trees.call(), before * 1.6, "and not without end")


func test_a_name_with_no_room_around_it_is_in_nobodys_way() -> void:
	var tom := _villager("tom")
	var house: Place = _world.entities["reed_house"]
	for place: Place in _world.entities_of("place"):
		if not place.wild.is_empty():
			place.position = house.position  # as if a building had closed in around it
			assert_eq(_world.spots_at(place.id).size(), 0)
	tom.position = house.position
	tom.make_way(_world)
	assert_true(_world.can_stand_on(tom.position), "out from under the house")


func test_two_at_a_tree_and_the_third_takes_another() -> void:
	var all: Array = _world.entities_of("villager").slice(0, 3)
	for villager: Villager in all:
		villager.position = Vector2(-30, 20)
		villager.place = ""
		assert_true(villager._walk_to_a_thing(_world.entities["forest_1"], _world))
	assert_eq(all[0].thing, all[1].thing)
	assert_ne(all[2].thing, all[0].thing)


func test_a_shoal_is_fished_from_the_beach() -> void:
	var tom := _villager("tom")
	assert_true(tom.walk_to("shoals", _world))
	var shoal: Vector2 = _wilds.spot_of(tom.thing)
	assert_gt(shoal.length(), _world.island_radius, "it swims in the sea")
	assert_lt(tom.standing_spot().length(), _world.island_radius)
	assert_lt(tom.standing_spot().distance_to(shoal), 11.0)
	assert_eq(_wilds.kind_of(tom.thing)["id"], "fish")
	for id: String in ["fishing_spot", "shell_beach"]:
		assert_false(_world.entities[id].has_some(), "nothing to gather, only a place now")


func test_whoever_fished_at_the_old_spot_goes_to_the_shoals() -> void:
	var tom := _villager("tom")
	_world.entities["fishing_spot"].resource = {"item": "food", "minutes_per_unit": 30}
	tom.order = {"id": "gather", "target": "fishing_spot", "until_tick": 0}
	tom.habits = [{"id": "go_to", "target": "fishing_spot"}]
	OldForests.fish_elsewhere(_world)
	assert_eq(tom.order["target"], "shoals")
	assert_eq(tom.habits[0]["target"], "fishing_spot", "one can still go there")
	assert_eq(_world.entities["fishing_spot"].resource, {})


func test_what_is_left_there_is_counted() -> void:
	var forest: Place = _world.entities["forest_1"]
	var logs := 0
	for number: int in _wilds.things:
		if _wilds.is_tree(number):
			logs += _wilds.things[number][Wilds.LEFT]
	assert_eq(int(forest.left), logs)
	assert_false(_world.entities["berry_bushes"].has_some(), "it's spring")
	for number: int in _wilds.things.keys():
		if _wilds.is_tree(number):
			_wilds.remove(number, Wilds.CLEARED)
	_wilds.harvest.recount(_world)
	assert_false(forest.has_some())
	assert_ne(Gathering.problem_with(forest, _world), "")


func test_clients_get_no_place_for_a_name() -> void:
	var ids: Array = Messages.world_static(_world)["places"].map(
		func(place: Dictionary) -> String: return place["id"]
	)
	for id: String in ["forest_1", "berry_bushes", "nut_trees", "mushroom_glade", "reed_bed"]:
		assert_does_not_have(ids, id)
	assert_has(ids, "quarry_1")
	var tom := _villager("tom")
	_world.happenings.tell("find", "Tom found something", ["tom"], _world, {"where": "forest_1"})
	var rows: Array = _world.happenings.since(_world.happenings.count - 1)
	var news: Dictionary = Messages.happenings(rows, _world)["happenings"][0]
	assert_eq(Vector2(news["x"], news["z"]), tom.position, "where he was, and not any tree")


func test_a_plot_is_cleared_and_its_wood_is_for_the_building() -> void:
	var is_tall := func(n: int) -> bool: return _wilds.things[n][Wilds.LEFT] == 18
	var tree: int = _wilds.things.keys().filter(is_tall)[0]
	var spot := _wilds.spot_of(tree)
	var before: int = _world.stores.made.get("wood", 0) - _world.stores.used.get("wood", 0)
	var site := Construction.begin("house", spot, _world)
	assert_eq(_wilds.within(spot, site.radius), [] as Array[int])
	assert_gte(site.project["delivered"]["wood"], 18)
	var held: int = _world.stores.made["wood"] - _world.stores.used["wood"]
	var stored: int = _world.stores.totals(_world).get("wood", 0)
	assert_gte(held, before)
	assert_eq(held, stored, "nothing got lost in the counting")


func test_an_older_world_gets_names_instead_of_spots() -> void:
	var forest: Place = _world.entities["forest_1"]
	forest.wild = ""
	forest.radius = 6.0
	forest.resource.merge({"amount": 600.0, "regrow_per_day": 30.0})
	_world.forget_paths()
	assert_false(_world.can_stand_on(forest.position))
	assert_eq(NewWorld.add_new_places(_world), "")
	assert_eq([forest.wild, "amount" in forest.resource], ["tree", false])
	assert_true(forest.has_some())
	assert_eq(int(forest.is_overused), 0)


## As in his village: he had planted a forest, and people had planted trees in both (#727).
func test_an_older_world_with_a_planted_forest_goes_on() -> void:
	var second: Place = _world.spawn("place", "forest_2")
	var old := {"item": "wood", "minutes_per_unit": 15, "amount": 200.0, "regrow_per_day": 10.0}
	second.setup(
		{"label": "The forest 2", "x": 60, "z": -50, "radius": 6, "provides": [], "resource": old}
	)
	_world.planting.load_state(
		{
			"at_first": {"forest_1": 600.0, "forest_2": 200.0},
			"young": [{"place": "forest_1", "day": -99}, {"place": "forest_2", "day": -99}]
		}
	)
	var tom := _villager("tom")
	tom.goals = [{"id": "gather", "target": "forest_2", "is_reached": false, "until_tick": 0}]
	tom.task = {"id": "gather", "target": "forest_2", "until_tick": 0}
	var trees := _wilds.things.size()
	assert_eq(NewWorld.add_new_places(_world), "")
	assert_does_not_have(_world.entities, "forest_2")
	assert_eq(tom.goals[0]["target"], "forest_1")
	assert_gt(_wilds.within(Vector2(60, -50), 14.0).size(), 10, "there are trees now")
	assert_gt(_wilds.things.size(), trees + 10)
	for i in DAY:
		_world.step()
	assert_eq(_world.planting._young, [] as Array[Dictionary], "the planted ones are big now")


func test_his_forest_is_trees() -> void:
	var before := _wilds.things.size()
	var at := Vector2(60, -50)
	var done: Dictionary = _world.powers.use(
		{"power": "plant_forest", "at": {"x": at.x, "z": at.y}}, _world
	)
	assert_true(done["done"], done["text"])
	assert_gt(_wilds.things.size(), before + 10)
	assert_gt(_wilds.within(at, 14.0).size(), 10)
	assert_does_not_have(_world.entities, "forest_2")


func test_a_save_in_the_middle_of_the_chopping_goes_on_the_same() -> void:
	var tom := _told("tom", "forest_1")
	assert_true(_step_until(func() -> bool: return not _wilds._chopped.is_empty()))
	var store := SaveStore.new("user://test_wild_harvest_%d" % Time.get_ticks_usec())
	assert_true(store.write(_world), store.error)
	var copy := NewWorld.create(Content.load_object("config", "world"))
	assert_eq(copy.restore(store.read(store.path_for(_world.world_id))), "")
	assert_eq([copy.entities["tom"].thing, copy.wilds._chopped], [tom.thing, _wilds._chopped])
	for i in 200:
		_world.step()
		copy.step()
	assert_eq(copy.wilds.things, _wilds.things)
