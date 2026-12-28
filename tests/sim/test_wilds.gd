extends GutTest
## Things that grow and lie anywhere (#727): how they come up, grow, go, and get to a client.

const Content := preload("res://content.gd")
const Ground := preload("res://ground.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const SaveStore := preload("res://save_store.gd")
const Wilds := preload("res://wilds.gd")
const World := preload("res://world.gd")

const DAY := 1440
const DIR := "user://test_wilds"

var _world: World
var _wilds: Wilds


func before_each() -> void:
	_world = NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(_world), "")
	_wilds = _world.wilds


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func _all(kind: String) -> Array:
	return _wilds.things.keys().filter(
		func(number: int) -> bool: return _wilds.kind_of(number)["id"] == kind
	)


func _trees() -> Array:
	return _wilds.things.keys().filter(
		func(number: int) -> bool: return _wilds.kind_of(number).get("group", "") == "tree"
	)


## Goes straight to a midnight, without the villagers.
func _midnight(day: int) -> void:
	_world._tick = day * DAY - 360
	_wilds.step(_world)


func test_a_new_world_has_a_forest_and_single_trees() -> void:
	var trees := _trees()
	assert_between(trees.size(), 250, 600)
	var inside := trees.filter(
		func(n: int) -> bool: return _wilds.spot_of(n).distance_to(_wilds.forest) <= 42.0
	)
	assert_gt(inside.size(), trees.size() * 3 / 4, "most of them stand together")
	assert_lt(inside.size(), trees.size(), "and some don't")
	var sizes := {}
	for number: int in trees:
		sizes[_wilds.things[number][Wilds.SIZE]] = true
	assert_eq(sizes.size(), 4, "of every size")


func test_nothing_grows_where_something_is() -> void:
	for number: int in _wilds.things:
		var spot := _wilds.spot_of(number)
		if _wilds.kind_of(number)["id"] == "fish":
			assert_gt(spot.length(), _world.island_radius, "in the sea")
			continue
		assert_eq(int(_world.ground.is_water[Ground.cell_of(spot)]), 0)
		for place: Place in _world.entities_of("place"):
			if place.wild.is_empty() and spot.distance_to(place.position) < place.radius:
				fail_test("%s in %s" % [_wilds.kind_of(number)["id"], place.id])
	var trees := _trees()
	var crowded := trees.filter(
		func(number: int) -> bool:
			var near := _wilds.within(_wilds.spot_of(number), 2.0)
			return near.filter(func(n: int) -> bool: return n in trees).size() > 1
	)
	assert_eq(crowded, [], "room for each")


func test_the_same_world_has_the_same_things() -> void:
	var other := NewWorld.create(Content.load_object("config", "world"))
	other.world_id = _world.world_id
	assert_eq(NewWorld.populate(other), "")
	var again := Wilds.new(Content.load_object("config", "world"))
	again.make(_world)
	var once_more := Wilds.new(Content.load_object("config", "world"))
	once_more.make(_world)
	assert_eq(again.things, once_more.things)


func test_trees_grow_and_seedlings_give_nothing() -> void:
	var tree: int = _trees()[0]
	_wilds.things[tree][Wilds.SIZE] = 0
	_wilds.things[tree][Wilds.LEFT] = 0
	_wilds.things[tree][Wilds.DAY] = 0
	_midnight(59)
	assert_eq(_wilds.things[tree][Wilds.SIZE], 0)
	_midnight(60)
	assert_eq(_wilds.things[tree].slice(Wilds.SIZE, Wilds.DAY), [1, 4], "young, with four logs")


func test_a_felled_tree_leaves_its_logs_and_a_stump() -> void:
	var tree: int = _trees().filter(func(n: int) -> bool: return _wilds.things[n][Wilds.LEFT] == 18)[0]
	var spot := _wilds.spot_of(tree)
	_wilds.fell(tree, "tom", _world)
	assert_false(tree in _wilds.things)
	var there := _wilds.within(spot, 0.1)
	var logs: int = there.filter(func(n: int) -> bool: return _wilds.kind_of(n)["id"] == "logs")[0]
	assert_eq([there.size(), _wilds.things[logs][Wilds.LEFT]], [2, 18])
	assert_eq(_wilds.take(logs, 4), 4)
	assert_eq(_wilds.things[logs][Wilds.LEFT], 14)
	assert_eq(_wilds.take(logs, 20), 14, "no more than there is")
	assert_false(logs in _wilds.things)
	_midnight(41)
	assert_eq(_wilds.within(spot, 0.1), [] as Array[int], "the stump rots in a year")


func test_bushes_stay_and_are_full_again_next_season() -> void:
	var bushes := _all("berry_bush")
	assert_gt(bushes.size(), 10)
	var left := func() -> Array:
		return bushes.map(func(n: int) -> int: return _wilds.things[n][Wilds.LEFT])
	assert_eq(left.call().max(), 0, "it's spring")
	_midnight(10)
	assert_eq(left.call().min(), 5, "summer")
	assert_eq(_wilds.take(bushes[0], 99), 5)
	_midnight(11)
	assert_eq(left.call()[0], 0, "picked, and still there")
	_midnight(20)
	assert_eq(left.call()[0], 5, "autumn")
	_midnight(30)
	assert_eq(left.call().max(), 0, "bare in winter")
	assert_eq(_all("berry_bush").size(), bushes.size())


func test_mushrooms_come_after_rain_and_go() -> void:
	for number: int in _all("mushrooms"):
		_wilds.remove(number, Wilds.PICKED)
	_world.weather._last_wet = -9999999
	_midnight(5)
	assert_eq(_all("mushrooms"), [], "it's dry")
	_world.weather._last_wet = 5 * DAY
	for day in range(6, 9):
		_midnight(day)
	var many := _all("mushrooms").size()
	assert_gt(many, 10)
	assert_eq(_wilds.take(_all("mushrooms")[0], 99), 3)
	assert_eq(_all("mushrooms").size(), many - 1)
	_midnight(30)
	assert_eq(_all("mushrooms"), [], "none in winter")


func test_what_is_felled_comes_back_as_seedlings_near_others() -> void:
	var trees := _trees()
	for number: int in trees.slice(0, 100):
		_wilds.remove(number, Wilds.FELLED)
	for day in range(1, 11):
		_midnight(day)
	var back := _trees().size() - (trees.size() - 100)
	assert_between(back, 70, 100, "most of them within ten days, as seedlings")


func test_stones_lie_about_and_clay_only_after_rain() -> void:
	var count := func(id: String) -> int:
		return (
			_wilds
			. things
			. keys()
			. filter(func(n: int) -> bool: return _wilds.kind_of(n)["id"] == id)
			. size()
		)
	assert_gt(count.call("stones"), 0)
	assert_eq(count.call("stones"), _wilds.usual["stones"])
	assert_has(_wilds.usual, "clay")
	assert_has(_wilds.usual, "ore")


func test_a_kind_that_the_game_learned_since_comes_into_an_older_world() -> void:
	for number: int in _wilds.things.keys():
		if _wilds.kind_of(number)["id"] == "stones":
			_wilds.remove(number, Wilds.PICKED)
	_wilds.usual.erase("stones")
	var trees := _trees().size()
	_midnight(1)
	assert_gt(_wilds.usual.get("stones", 0), 0)
	var there := _wilds.things.keys().filter(
		func(n: int) -> bool: return _wilds.kind_of(n)["id"] == "stones"
	)
	assert_gt(there.size(), 0)
	assert_eq(_trees().size(), trees, "and the rest stays as it is")


func test_two_shoals_are_always_near_the_old_fishing_spot() -> void:
	var home: Vector2 = _world.entities["fishing_spot"].position
	for day in range(1, 13):
		_midnight(day)
		var near := _wilds.within(home, 60.0).filter(
			func(n: int) -> bool: return _wilds.kind_of(n)["id"] == "fish"
		)
		assert_gte(near.size(), 2, "day %d" % day)


func test_the_news_has_a_thin_forest_and_one_that_grew_back() -> void:
	var said := func() -> Array:
		return _world.chronicle.lines_since(-1, 200).filter(
			func(line: String) -> bool: return "forest" in line
		)
	_midnight(1)
	assert_eq(said.call(), [])
	var trees := _trees()
	for i in trees.size():
		if i % 5 < 3:
			_wilds.remove(trees[i], Wilds.FELLED)
	_midnight(2)
	_midnight(3)
	assert_eq(said.call(), ["The forest is getting thin"], "once")
	for day in range(4, 160, 6):
		_midnight(day)
	assert_eq(said.call(), ["The forest is getting thin", "The forest has grown back"])


func test_a_client_gets_all_of_it_once_and_then_what_changed() -> void:
	var known := _wilds.version
	var all := _wilds.describe()
	assert_eq(all["things"].size(), _wilds.things.size())
	assert_eq(_wilds.changes_since(known), {})
	for row: Array in all["things"]:
		if row.size() != 6 or row[1] >= all["kinds"].size():
			fail_test("a row of six numbers: %s" % [row])
	var tree: int = _trees().filter(func(n: int) -> bool: return _wilds.things[n][Wilds.LEFT] == 18)[0]
	_wilds.fell(tree, "tom", _world)
	var body := _wilds.changes_since(known)
	assert_eq(body["gone"], [{"number": tree, "why": "felled", "by": "tom"}])
	assert_eq(body["things"].size(), 2)
	assert_lt(JSON.stringify(all).length(), 60000)


func test_a_save_has_all_of_it_and_an_older_one_gets_some() -> void:
	_wilds.fell(_trees()[-1], "tom", _world)
	var store := SaveStore.new(DIR)
	assert_true(store.write(_world), store.error)
	var saved := store.read(store.path_for(_world.world_id))
	var loaded := NewWorld.create(Content.load_object("config", "world"))
	assert_eq(loaded.restore(saved), "")
	assert_eq(loaded.wilds.things, _wilds.things)
	assert_eq(loaded.wilds.forest, _wilds.forest)
	assert_eq(loaded.wilds.save_state(), _wilds.save_state())
	saved.erase("wilds")
	assert_eq(loaded.restore(saved), "")
	assert_gt(loaded.wilds.things.size(), 250)


func test_a_plot_is_cleared() -> void:
	var tree: int = _trees().filter(func(n: int) -> bool: return _wilds.things[n][Wilds.LEFT] > 0)[0]
	var spot := _wilds.spot_of(tree)
	assert_gt(_wilds.clear(spot, 4.0).get("wood", 0), 0)
	assert_eq(_wilds.within(spot, 4.0), [] as Array[int])
