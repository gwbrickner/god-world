extends GutTest
## Food in stores spoils, and slower with a drying rack (decision 0028, point 8).

const Content := preload("res://content.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const World := preload("res://world.gd")

const DAY := 1440
const FULL_STORE := 90

var _world: World
var _store: Place


func before_each() -> void:
	var config := Content.load_object("config", "world").duplicate(true)
	config["cold"]["on"] = false  # fires would burn the wood counted here
	config["starting_stock"] = {"food_store": {"food": FULL_STORE, "wood": 50}}
	config["economy"]["spoil_per_day"] = 0.05
	_world = NewWorld.create(config)
	assert_eq(NewWorld.populate(_world), "")
	_world.routine = null  # nobody eats or gathers
	_store = _world.entities["food_store"]


func _next_midnights(count: int) -> void:
	for i in count * DAY:
		_world.step()


func _add_drying_rack() -> void:
	var building := Content.load_object("buildings", "drying_rack")
	var data: Dictionary = building["place"].merged(
		{"label": building["label"], "x": 30, "z": 30, "radius": 2}
	)
	_world.spawn("place", "rack").setup(data)


func test_a_share_of_the_food_spoils_each_midnight() -> void:
	while _world.calendar.minute_of_day(_world.tick) != DAY - 1:
		_world.step()
	assert_eq(_store.stock["food"], FULL_STORE)
	_world.step()
	assert_eq(_store.stock["food"], FULL_STORE - 4, "4.5, and the half counts later")
	assert_almost_eq(_store.spoiling["food"], 0.5, 0.001)
	_next_midnights(1)
	assert_eq(_store.stock["food"], FULL_STORE - 8, "0.5 + 4.3")
	assert_eq(_store.stock["wood"], 50, "only food spoils")


func test_spoiled_food_counts_as_used() -> void:
	_next_midnights(5)
	var gone: int = FULL_STORE - _store.stock["food"]
	assert_gt(gone, 0)
	assert_eq(_world.stores.used, {"food": gone})
	assert_eq(_world.stores.made["food"], FULL_STORE)


func test_a_drying_rack_slows_it_a_lot() -> void:
	_next_midnights(10)
	var without: int = FULL_STORE - _store.stock["food"]
	before_each()
	_add_drying_rack()
	_next_midnights(10)
	var with_rack: int = FULL_STORE - _store.stock["food"]
	assert_between(without, 34, 38)
	assert_between(with_rack, 7, 9)


func test_a_little_food_spoils_in_the_end() -> void:
	_store.stock["food"] = 2
	_world.stores.made["food"] = 2
	_next_midnights(40)
	assert_does_not_have(_store.stock, "food")


func test_reserved_food_does_not_spoil() -> void:
	while _world.calendar.minute_of_day(_world.tick) != DAY - 1:
		_world.step()
	var tom: RefCounted = _world.entities["tom"]
	assert_eq(_world.stores.reserve(tom, "food_store", "food", 88, _world), 88)
	_world.step()
	assert_eq(_store.stock["food"], 88)
	assert_eq(_world.stores.available("food_store", "food", _world), 0)


func test_a_save_keeps_what_is_half_spoiled() -> void:
	_add_drying_rack()
	_next_midnights(1)
	for id: String in ["food_store", "rack"]:
		var place: Place = _world.entities[id]
		var loaded: Place = _world.spawn("place", "copy_of_" + id)
		loaded.load_state(JSON.parse_string(JSON.stringify(place.save_state(), "", true, true)))
		assert_eq(loaded.save_state(), place.save_state())
	var old: Dictionary = _store.save_state()
	old.erase("spoiling")
	old.erase("spoil_factor")
	var older: Place = _world.spawn("place", "older")
	older.load_state(old)
	assert_eq([older.spoiling, older.spoil_factor], [{}, 1.0])


func test_known_techs_slow_it_too() -> void:
	_next_midnights(10)
	var without: int = FULL_STORE - _store.stock["food"]
	before_each()
	_world.techs.known["smoking"] = 1
	_next_midnights(10)
	var with_smoking: int = FULL_STORE - _store.stock["food"]
	assert_almost_eq(float(with_smoking), without * 0.7, 2.0)
