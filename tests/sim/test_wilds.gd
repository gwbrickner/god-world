extends GutTest
## Things that grow and lie anywhere (#727): how they come up, grow, go, and get to a client.

const Content := preload("res://content.gd")
const Ground := preload("res://ground.gd")
const MessageSchemas := preload("res://message_schemas.gd")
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
		assert_eq(int(_world.ground.is_water[Ground.cell_of(spot)]), 0)
		for place: Place in _world.entities_of("place"):
			if spot.distance_to(place.position) < place.radius:
				fail_test("%s in %s" % [_wilds.kind_of(number)["id"], place.id])
	for number: int in _trees():
		assert_eq(_wilds.within(_wilds.spot_of(number), 2.0).size(), 1, "room for each")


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


func test_berries_come_in_summer_and_go_in_winter() -> void:
	assert_eq(_all("berry_bush"), [], "it's spring")
	for day in range(10, 26):
		_midnight(day)
	var many := _all("berry_bush").size()
	assert_gt(many, 10)
	var picked: int = _all("berry_bush")[0]
	_wilds.take(picked, 99)
	assert_eq(_all("berry_bush").size(), many - 1)
	_midnight(30)
	assert_eq(_all("berry_bush"), [])


func test_what_is_felled_comes_back_slowly_and_near_others() -> void:
	var trees := _trees()
	for number: int in trees.slice(0, 100):
		_wilds.remove(number, Wilds.FELLED)
	for day in range(1, 11):
		_midnight(day)
	var back := _trees().size() - (trees.size() - 100)
	assert_between(back, 10, 45, "about a quarter in ten of forty days")


func test_a_client_gets_all_of_it_once_and_then_what_changed() -> void:
	var known := _wilds.version
	var all := _wilds.describe()
	assert_eq(all["things"].size(), _wilds.things.size())
	assert_eq(_wilds.changes_since(known), {})
	assert_eq(_check(all), "")
	var tree: int = _trees().filter(func(n: int) -> bool: return _wilds.things[n][Wilds.LEFT] == 18)[0]
	_wilds.fell(tree, "tom", _world)
	var body := _wilds.changes_since(known)
	assert_eq(body["gone"], [{"number": tree, "why": "felled", "by": "tom"}])
	assert_eq(body["things"].size(), 2)
	assert_eq(_check(body), "")
	assert_lt(JSON.stringify(all).length(), 60000)


func _check(body: Dictionary) -> String:
	var message := {"v": 1, "type": "wilds", "id": "sim-1", "tick": 1, "body": body}
	return MessageSchemas.new().check(JSON.parse_string(JSON.stringify(message)))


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
