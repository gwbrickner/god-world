extends GutTest
## Rats in full stores (#319).

const Content := preload("res://content.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const VillageNeeds := preload("res://village_needs.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440

var _config: Dictionary
var _world: World
var _store: Place


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_config["mistakes"]["on"] = false  # see test_taboos.gd
	_config["accidents"]["on"] = false
	_config["sickness"]["on"] = false
	_make_world()


func _make_world() -> void:
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")
	_store = _world.entities["food_store"]


func _stock(food: int) -> void:
	_world.stores.made["food"] = food
	_world.stores.used.erase("food")
	_store.food_from.clear()
	_store.stock["food"] = food


## Only the rats' own rule.
func _midnights(count: int) -> void:
	for i in count:
		_world._tick += DAY - _world.calendar.minute_of_day(_world.tick)
		_world.rats.step(_world)


func test_they_come_faster_the_more_food_there_is_and_leave_when_it_runs_out() -> void:
	_stock(150)
	_midnights(3)
	assert_eq(_store.rats, 0.0, "that's an ordinary store")
	_stock(225)
	_midnights(1)
	assert_almost_eq(_store.rats, 0.05, 0.001)
	_stock(1000)
	_midnights(1)
	assert_almost_eq(_store.rats, 0.15, 0.001)
	_stock(10)
	_midnights(2)
	assert_eq(_store.rats, 0.0)


func test_they_eat_a_little_and_never_the_last_days_worth() -> void:
	_stock(1000)
	_store.rats = 1.0
	_midnights(1)
	assert_eq(_store.stock["food"], 970)
	assert_eq(_world.stores.used["food"], 30)
	_stock(60)  # about two days for eight
	_store.rats = 1.0
	_midnights(1)
	assert_eq(_store.stock["food"], 60)


func test_a_drying_rack_nearby_holds_them_back() -> void:
	_stock(500)
	var rack: Place = _world.spawn("place", "rack")
	rack.setup(
		{"label": "drying rack", "x": 0, "z": 0, "radius": 1, "provides": [], "spoil_factor": 0.2}
	)
	rack.position = _store.position + Vector2(10, 0)
	_midnights(1)
	assert_almost_eq(_store.rats, 0.05, 0.001)
	rack.position = _store.position + Vector2(40, 0)
	_midnights(1)
	assert_almost_eq(_store.rats, 0.15, 0.001, "too far away")


func test_one_line_when_they_get_bad_and_the_village_needs_say_so() -> void:
	_stock(500)
	_midnights(10)
	assert_eq(_world.chronicle.lines_since(-1, 100), ["Rats got into the food store"])
	var lines := VillageNeeds.lines(["drying_rack"], _world)
	assert_eq(lines, ["Food in the stores spoils, and there's no drying rack, and rats get at it"])


func test_someone_who_brings_food_clears_them_out() -> void:
	_stock(500)
	_store.rats = 0.9
	_store.has_many_rats = true
	var seen := {}
	for i in DAY:
		_world.step()
		for villager: Villager in _world.entities_of("villager"):
			if villager.task.get("id") == "clear_rats":
				seen[villager.id] = true
				if not villager.is_walking() and villager.task["minutes"] > 0:
					seen["text"] = Messages.activity_text(villager, _world)
	assert_false(_store.has_many_rats)
	assert_lt(_store.rats, 0.6)
	assert_eq(seen.size(), 2, "one at a time: %s" % [seen])
	assert_eq(seen.get("text"), "clearing rats out of the food store")


func test_turned_off_there_are_none() -> void:
	_config["rats"]["on"] = false
	_make_world()
	_stock(500)
	_store.rats = 0.5
	_midnights(1)
	assert_eq([_store.rats, _store.stock["food"]], [0.0, 500])


func test_they_are_saved_and_older_saves_have_none() -> void:
	_store.rats = 0.7
	_store.has_many_rats = true
	_store.gnawed = 0.3
	var state: Dictionary = JSON.parse_string(JSON.stringify(_store.save_state(), "", true, true))
	var copy := Place.new()
	copy.load_state(state)
	assert_eq([copy.rats, copy.has_many_rats, copy.gnawed], [_store.rats, true, _store.gnawed])
	for field: String in ["rats", "has_many_rats", "gnawed"]:
		state.erase(field)
	copy = Place.new()
	copy.load_state(state)
	assert_eq([copy.rats, copy.has_many_rats, copy.gnawed], [0.0, false, 0.0])


func test_cats_keep_them_down_better_the_longer_they_live_there() -> void:
	_stock(100000)
	_store.rats = 1.0
	_store.cats = 1
	_midnights(1)
	assert_gt(_store.rats, 0.99, "the first day it only looks around")
	_midnights(10)
	var before := _store.rats
	_midnights(1)
	assert_lt(_store.rats, before - 0.02)
	_midnights(100)
	assert_almost_eq(_store.rats, 0.45, 0.06, "some are always left where there's so much food")
	_store.cats = 2
	_midnights(100)
	assert_almost_eq(_store.rats, 0.2, 0.06)
	_store.cats = 0
	_midnights(1)
	assert_eq(_store.cat_days, 0)
