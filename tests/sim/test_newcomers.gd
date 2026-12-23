extends GutTest
## Newcomers by boat (#356).

const Content := preload("res://content.gd")
const Construction := preload("res://construction.gd")
const NewWorld := preload("res://new_world.gd")
const Newcomers := preload("res://newcomers.gd")
const Place := preload("res://place.gd")
const SaveStore := preload("res://save_store.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const DIR := "user://gut_boat_saves"

var _config: Dictionary
var _world: World
var _boats: Newcomers


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_make_world()


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func _make_world() -> void:
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")
	_boats = _world.newcomers
	_world.stores._change(_world.entities["food_store"].stock, "food", 2000)
	_world.stores._change(_world.stores.made, "food", 2000)


func _new_ones() -> Array:
	return _world.entities_of("villager").filter(
		func(villager: Villager) -> bool: return villager.family not in ["holt", "fenn", "reed"]
	)


func test_the_need_is_who_could_marry_nobody() -> void:
	# Jory is 19 and Elsie 6. Everyone else is married or too old.
	assert_eq(_boats.need(_world), 1.0)
	assert_almost_eq(_boats.chance(_world), 0.65, 0.0001)
	_world.entities["elsie"].age = 17.0
	assert_eq(_boats.need(_world), 0.0, "they could marry one day")
	assert_almost_eq(_boats.chance(_world), 0.05, 0.0001)
	_world.entities["elsie"].parents.assign(["ana"])
	assert_eq(_boats.need(_world), 1.0, "not brother and sister")


func test_a_village_without_a_couple_needs_people_most() -> void:
	_world.entities["elsie"].age = 17.0  # so that she and Jory could marry one day
	assert_eq(_boats.need(_world), 0.0)
	for id: String in ["ana", "hanne", "mira", "tom", "lise", "oskar"]:
		_world.entities[id].age = 65.0  # too old for children
	assert_eq(_boats.need(_world), 1.0)
	_world.entities.erase("jory")
	_world.entities.erase("elsie")
	assert_eq(_boats.need(_world), 1.0, "also when nobody is single")
	_boats._land(3, _world)
	assert_eq(_new_ones().size(), 2, "two, who could marry each other")


func test_who_comes_is_of_an_age_that_fits() -> void:
	_world.entities["jory"].age = 40.0  # nobody under 25 could marry them
	for i in 5:
		_make_world()
		_world.world_id = "luck %d" % i
		_world.entities["jory"].age = 40.0
		_boats._land(3, _world)
		assert_between(_new_ones()[0].age, 25.0, 30.0)
		assert_true(_world.courting.could_marry(_new_ones()[0], _world.entities["jory"], _world))


func test_a_boat_brings_one_or_two_strangers_who_stay() -> void:
	_boats._land(3, _world)
	var new := _new_ones()
	assert_between(new.size(), 1, 2)
	assert_eq(_boats.came, 1)
	for villager: Villager in new:
		assert_between(villager.age, 18.0, 30.0)
		assert_eq(villager.traits.size(), 4)
		assert_eq(villager.needs.size(), _world.entities["tom"].needs.size())
		assert_true(villager.house in _world.entities)
		assert_ne(villager.trade, "")
		assert_between(villager.looks["skin"], 1, 5)
		assert_eq(villager.place, Newcomers.BEACH)
		assert_eq(_world.relationships.score(villager, _world.entities["tom"]), 0.0)
	assert_eq(_world.chronicle.history[-1]["kind"], "arrival")
	assert_string_starts_with(_world.chronicle.history[-1]["text"], "A boat brought ")


func test_nobody_comes_without_a_bed_or_food_or_room_or_so_soon() -> void:
	assert_true(_boats._is_welcome(2, 30, _world))
	_boats.last_day = 15
	assert_false(_boats._is_welcome(1, 30, _world), "too soon")
	assert_true(_boats._is_welcome(1, 35, _world))
	_boats.last_day = -99
	assert_false(_boats._is_welcome(5, 30, _world), "four beds are free")
	_config["births"]["max_villagers"] = 9
	_make_world()
	assert_true(_boats._is_welcome(1, 30, _world))
	assert_false(_boats._is_welcome(2, 30, _world), "at the cap")
	_world.entities["food_store"].stock["food"] = 10
	assert_false(_boats._is_welcome(1, 30, _world), "a famine")


func test_they_walk_to_the_well_and_live_on() -> void:
	_boats.due_day = 0
	while _world.calendar.minute_of_day(_world.tick) != 10 * 60 + 1:
		_world.step()
	var new := _new_ones()
	assert_gt(new.size(), 0)
	var was_at_well := false
	for i in DAY:
		_world.step()
		was_at_well = was_at_well or new[0].place == "well"
	assert_true(was_at_well)
	for i in DAY:
		_world.step()
	assert_eq(_new_ones().size(), new.size())
	assert_ne(new[0].job, "", "at work the next day")


func test_a_boat_comes_in_most_needy_seasons_and_rarely_otherwise() -> void:
	var needy := 0
	for season in 200:
		needy += int(_boats._roll_a_day(season * 10, _world) >= 0)
	assert_between(needy, 100, 160)
	_world.entities["elsie"].age = 17.0
	var calm := 0
	for season in 200:
		var day := _boats._roll_a_day(season * 10, _world)
		calm += int(day >= 0)
		assert_true(day == -1 or day / 10 == season)
	assert_between(calm, 2, 22)


func test_it_is_saved_with_them_and_can_be_turned_off() -> void:
	_boats._land(3, _world)
	_boats.due_day = 25
	var store := SaveStore.new(DIR)
	assert_true(store.write(_world), store.error)
	var copy := NewWorld.create(_config)
	assert_eq(copy.restore(store.read(store.path_for(_world.world_id))), "")
	assert_eq(copy.newcomers.save_state(), {"came": 1, "last_day": 3, "due_day": 25})
	for villager: Villager in _new_ones():
		assert_eq(copy.entities[villager.id].save_state(), villager.save_state())
	copy.newcomers.load_state({})
	assert_eq(copy.newcomers.due_day, -1)
	_config["newcomers"]["on"] = false
	_make_world()
	_boats.due_day = 0
	for i in DAY:
		_world.step()
	assert_eq(_new_ones(), [])
