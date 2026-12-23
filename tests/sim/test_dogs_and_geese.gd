extends GutTest
## Dogs, cats and the goose mafia (#347).

const Animal := preload("res://animal.gd")
const Content := preload("res://content.gd")
const Geese := preload("res://geese.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Pets := preload("res://pets.gd")
const Place := preload("res://place.gd")
const SaveStore := preload("res://save_store.gd")
const BrainLink := preload("res://brain_link.gd")
const Thoughts := preload("res://thoughts.gd")
const Speed := preload("res://speed.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const DIR := "user://gut_goose_saves"

var _config: Dictionary
var _world: World
var _tom: Villager
var _store: Place


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_config["weather"]["on"] = false
	_make_world()


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func _make_world() -> void:
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")
	_tom = _world.entities["tom"]
	_store = _world.entities["food_store"]


func _give(item: String, count: int) -> void:
	for counts: Dictionary in [_store.stock, _world.stores.made]:
		counts[item] = counts.get(item, 0) + count


## Hours of the animals only, with everyone else standing still.
func _hours(count: int) -> void:
	for i in count * 60:
		_world._tick += 1
		for animal: Animal in _world.entities_of("animal"):
			animal.step(_world)
		_world.pets.step(_world)
		_world.geese.step(_world)


func _count(item: String) -> int:
	return _world.stores.totals(_world).get(item, 0)


func test_a_dog_stays_with_a_household_and_follows_its_person() -> void:
	_config["pets"]["dog_chance"] = 1.0
	_config["geese"]["on"] = false
	_make_world()
	_hours(24)
	var dogs := Pets.dogs(_world)
	assert_eq(dogs.size(), 1, "one for every two houses")
	var dog: Animal = dogs[0]
	assert_has(_config["pets"]["dog_names"], dog.name)
	var person: Villager = _world.entities[dog.owner]
	person.position = _world.free_spot_at("well", Vector2.ZERO, person)
	_hours(3)
	assert_lt(dog.position.distance_to(person.position), 2.0)
	_world.entities.erase(person.id)
	_hours(1)
	assert_ne(dog.owner, person.id)


func test_barking_costs_some_sleep_and_is_told_now_and_then() -> void:
	_config["pets"].merge({"dog_chance": 1.0, "bark_chance": 1.0}, true)
	_config["geese"]["on"] = false
	_make_world()
	_hours(18)
	var dog: Animal = Pets.dogs(_world)[0]
	var person: Villager = _world.entities[dog.owner]
	person.minutes_slept = 200
	_hours(2)
	assert_eq(person.minutes_slept, 185)
	_hours(48)
	var barks: Array = _world.chronicle.lines_since(-1, 99).filter(
		func(line: String) -> bool: return "barked" in line
	)
	assert_eq(barks.size(), 1)


func test_cats_come_where_rats_are_and_slow_them() -> void:
	_config["pets"]["cat_chance"] = 1.0
	_make_world()
	_hours(24)
	assert_eq(_store.cats, 0)
	assert_eq(_world.pets.rat_factor(_store), 1.0)
	_store.rats = 0.5
	_hours(72)
	assert_eq(_store.cats, 2)
	assert_eq(_world.pets.rat_factor(_store), 0.5)


func test_the_geese_take_one_thing_a_day_and_the_books_stay_right() -> void:
	_give("tool", 4)
	_give("lamp_oil", 4)
	_give("food", 500)
	_hours(24 * 4)
	assert_between(Geese.flock(_world).size(), 5, 7)
	var gone := 0
	for item: String in _world.geese.stash:
		gone += _world.geese.stash[item]
		assert_eq(_world.stores.made[item], _count(item) + _world.stores.used[item])
	assert_between(gone, 3, 4)


func test_every_goose_gets_to_the_store_and_home_again() -> void:
	_give("food", 500)
	_hours(24)
	var flock := Geese.flock(_world)
	for i in flock.size():
		for k in i:
			assert_gt(flock[i].position.distance_to(flock[k].position), 0.5, "not on one point")
	for visit in 3:
		_until_they_come()
		var store: Place = _world.entities[_world.geese.visiting]
		_hours(1)
		# They've just turned round, and are still there.
		for goose: Animal in flock:
			var far := goose.position.distance_to(store.position)
			assert_lt(far, store.radius + 4.0, "%s at the store" % goose.id)
		_hours(2)
		for goose: Animal in flock:
			assert_lt(goose.position.distance_to(_world.geese.nest), 1.3, "%s at home" % goose.id)


func test_a_goose_without_a_way_to_its_own_spot_goes_where_the_others_go() -> void:
	_give("food", 500)
	_hours(24)
	var goose: Animal = Geese.flock(_world)[0]
	var spot: Vector2 = _store.position + Vector2(_store.radius + 1.5, 0)
	var own := Geese._beside(spot, 0, Geese.flock(_world).size(), _world)
	var world := NoWay.new(_world, own)
	_world.geese._all_go(spot, world)
	assert_true(goose.is_walking())
	assert_eq(goose._path[-1], spot)


## A world in which nobody gets to one spot.
class NoWay:
	extends RefCounted
	var _real: World
	var _spot: Vector2

	func _init(real: World, spot: Vector2) -> void:
		_real = real
		_spot = spot

	func entities_of(kind: String) -> Array:
		return _real.entities_of(kind)

	func can_stand_on(at: Vector2) -> bool:
		return _real.can_stand_on(at)

	func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
		return PackedVector2Array() if to == _spot else _real.find_path(from, to)


func test_they_never_take_the_last_food_or_the_last_tool() -> void:
	_give("tool", 1)
	_store.stock["food"] = 10
	_hours(24 * 5)
	assert_eq(_world.geese.stash, {})
	assert_eq([_count("tool"), _count("food")], [1, 10])


func test_nobody_ends_up_with_more_treasures_than_the_contract_allows() -> void:
	_tom.treasures = ["a", "b", "c", "d", "e"]
	_hours(24)
	_world.geese.treasures = [["tom", "a blue bead"], ["nobody", "a comb"]]
	_world.geese._give_back(_tom, _world)
	assert_eq(_tom.treasures, ["c", "d", "e", "a blue bead", "a comb"])
	var card := Messages.villager_detail(_world, "re", "tom", {})
	assert_eq(card["villager"]["treasures"].size(), 5)
	var described: Dictionary = Thoughts.new(BrainLink.new(), _config)._describe(_tom, _world)
	assert_eq(described["treasures"].size(), 5)


func test_after_some_thefts_a_farmer_waits_for_them() -> void:
	var farmer := _tom
	farmer.job = "farmer"
	_give("food", 500)
	_world.geese.is_on = true
	_hours(24)
	assert_eq(_world.geese.theft_days.size(), 1)
	_until_they_come()
	assert_eq(_world.geese.task_for(farmer, _world), {}, "once can happen")
	var today: int = _world.calendar.days_elapsed(_world.tick)
	_world.geese.theft_days.assign([today, today, today])
	farmer.task = _world.geese.task_for(farmer, _world)
	assert_eq(farmer.task, {"id": "guard_store", "target": _store.id, "minutes": 0})
	assert_string_contains(Messages._task_text(farmer, _world), "against the geese")
	var copy := Geese.new(_config)
	copy.load_state(JSON.parse_string(JSON.stringify(_world.geese.save_state())))
	assert_eq(copy.save_state(), _world.geese.save_state())
	farmer.place = _store.id
	var food := _count("food")
	_hours(1)
	assert_eq(_count("food"), food, "nothing taken")
	assert_string_contains(_world.chronicle.lines_since(-1, 99).back(), "chased the geese away")
	assert_false(_world.geese.step_work(farmer, farmer.task, false, _world), "and back to work")
	var lines := func() -> int:
		return (
			_world
			. chronicle
			. lines_since(-1, 200)
			. filter(func(line: String) -> bool: return "chased the geese" in line)
			. size()
		)
	_until_they_come()
	_world.geese.theft_days.assign([today, today, today])
	farmer.task = {}
	farmer.task = _world.geese.task_for(farmer, _world)
	farmer.place = _store.id
	food = _count("food")
	_hours(1)
	assert_eq(_count("food"), food, "again nothing taken")
	assert_eq(lines.call(), 1, "and it's no news twice in a season")
	_until_they_come()
	_world.geese.theft_days.assign([today - 10, today - 11, today - 12])
	assert_eq(_world.geese.task_for(farmer, _world), {}, "long forgotten")


func _until_they_come() -> void:
	for i in 48:
		if not _world.geese.visiting.is_empty():
			return
		_hours(1)
	fail_test("they never came")


func test_a_nest_can_be_found_without_any_store() -> void:
	_hours(24)
	_give("tool", 2)
	_world.stores.use(_store, "tool", 2)
	for place: Place in _world.entities_of("place"):
		place.is_store = false
	_world.geese.stash = {}
	_world.geese.treasures = [["tom", "a blue bead"]]
	_tom.treasures = []
	_world.geese._give_back(_tom, _world)
	assert_eq(_tom.treasures, ["a blue bead"])
	_world.geese.stash = {"tool": 2}
	_tom.carrying = {}
	_world.geese._give_back(_tom, _world)
	assert_eq(_tom.carrying, {"tool": 2}, "in their hands until there's a store")


func test_they_get_bolder_until_someone_finds_the_nest() -> void:
	assert_eq(_world.geese.things_today(5), 1)
	assert_eq(_world.geese.things_today(12), 2)
	assert_eq(_world.geese.things_today(99), 3)
	_give("tool", 5)
	_give("food", 500)
	_tom.treasures = ["a rusty key"]
	_hours(24)
	_world.geese.stash = {"tool": 2, "food": 1}
	_world.stores.use(_store, "tool", 2)
	_world.stores.use(_store, "food", 1)
	_world.geese.treasures = [["tom", "a blue bead"]]
	var elsie: Villager = _world.entities["elsie"]
	elsie.position = _world.geese.nest
	var tools := _count("tool")
	_hours(1)
	assert_eq(_count("tool"), tools + 2)
	assert_eq(_tom.treasures, ["a rusty key", "a blue bead"])
	assert_eq(_world.geese.stash, {})
	assert_has(
		_world.chronicle.lines_since(-1, 99),
		"Elsie found the geese's nest: 2 tools, a basket of food and a blue bead"
	)
	elsie.position = Vector2.ZERO
	_hours(24 * 8)
	assert_eq(_world.geese.stash, {}, "they stay away for a while")


func test_animals_are_saved_and_shown() -> void:
	_config["pets"]["dog_chance"] = 1.0
	_make_world()
	_give("lamp_oil", 9)
	_hours(35)
	_store.cats = 1
	var store := SaveStore.new(DIR)
	assert_true(store.write(_world), store.error)
	var copy := NewWorld.create(_config)
	assert_eq(copy.restore(store.read(store.path_for(_world.world_id))), "")
	for id: String in _world.entities:
		assert_eq(copy.entities[id].save_state(), _world.entities[id].save_state())
	assert_eq(copy.geese.save_state(), _world.geese.save_state())
	var snapshot := Messages.snapshot(_world, Speed.new(_config["seconds_per_tick"]))
	assert_eq(snapshot["cats"], {"food_store": 1})
	var kinds := {}
	for animal: Dictionary in snapshot["animals"]:
		kinds[animal["kind"]] = kinds.get(animal["kind"], 0) + 1
		assert_eq(animal.has("name"), animal["kind"] == "dog")
	assert_eq(kinds["dog"], 1)
	assert_gt(kinds["goose"], 4)


func test_all_of_it_can_be_turned_off() -> void:
	_config["pets"]["on"] = false
	_config["geese"]["on"] = false
	_make_world()
	_give("lamp_oil", 9)
	_hours(24 * 4)
	assert_eq(_world.entities_of("animal"), [])
	assert_eq(_count("lamp_oil"), 9)
