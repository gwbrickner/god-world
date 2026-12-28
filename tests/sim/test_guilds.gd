extends GutTest
## Guilds (#340).

const Content := preload("res://content.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const SaveStore := preload("res://save_store.gd")
const Trades := preload("res://trades.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DIR := "user://gut_guild_saves"

var _config: Dictionary
var _world: World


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


func _cutters(days: Dictionary) -> void:
	for id: String in days:
		_world.entities[id].trade = "woodcutter"
		_world.entities[id].job = "woodcutter"
		_world.entities[id].practice_days = days[id]


func _form() -> void:
	_cutters({"ana": 5, "jory": 1, "oskar": 30, "tom": 9})
	_world.guilds._look_at("woodcutter", _world)


func _lines() -> Array:
	return _world.chronicle.lines_since(-1, 100)


func test_four_with_the_same_trade_form_one_and_the_best_is_master() -> void:
	_cutters({"ana": 5, "jory": 1, "oskar": 30})
	_world.guilds._look_at("woodcutter", _world)
	assert_eq(_world.guilds.masters, {})
	_form()
	assert_eq(_world.guilds.masters, {"woodcutter": "oskar"})
	assert_eq(_lines(), ["The woodcutters formed a guild, with Oskar as its master"])
	assert_eq(_world.chronicle.history[-1]["kind"], "guild")
	assert_eq(_world.chronicle.history[-1]["villager_ids"], ["oskar"])


func test_a_master_stays_until_they_leave_the_trade() -> void:
	_form()
	_world.entities["tom"].practice_days = 50
	_world.guilds._look_at("woodcutter", _world)
	assert_eq(_world.guilds.masters["woodcutter"], "oskar", "being better isn't enough")
	_world.entities["oskar"].trade = "builder"
	_world.guilds._look_at("woodcutter", _world)
	assert_eq(_lines()[-1], "Tom is the new master of the woodcutters' guild")
	for id: String in ["tom", "ana"]:
		_world.entities[id].trade = "farmer"
	_world.guilds._look_at("woodcutter", _world)
	assert_eq(_world.guilds.masters, {})
	assert_eq(_lines()[-1], "The woodcutters' guild ended")


func test_members_work_better_side_by_side() -> void:
	_form()
	var tom: Villager = _world.entities["tom"]
	var ana: Villager = _world.entities["ana"]
	for villager: Villager in [tom, ana]:
		villager.activity = "work"
		villager.place = "forest_1"
		villager.position = Vector2(-50, 30)
	assert_eq(_world.guilds.speed_of(tom, _world), 1.1)
	ana.position = Vector2(-50, 70)
	assert_eq(_world.guilds.speed_of(tom, _world), 1.0, "the forest is big")
	ana.position = tom.position
	ana.place = "quarry_1"
	assert_eq(_world.guilds.speed_of(tom, _world), 1.0)
	ana.place = "forest_1"
	tom.job = "builder"
	assert_eq(_world.guilds.speed_of(tom, _world), 1.0, "helping out elsewhere")


func test_the_less_practised_learn_faster_every_other_day() -> void:
	_form()
	var jory: Villager = _world.entities["jory"]
	for day: int in [2, 3]:
		for i in Trades.PRACTICE_MINUTES:
			Trades._practise(jory, day, _world)
	assert_eq(jory.practice_days, 1 + 2 + 1)
	assert_false(_world.guilds.is_taught(_world.entities["oskar"], 2, _world), "nobody knows more")


func test_a_guild_shifts_who_joins_and_never_blocks_a_trade_that_is_needed() -> void:
	_form()
	var lise: Villager = _world.entities["lise"]
	var elsie: Villager = _world.entities["elsie"]  # Tom's child
	var guilds: RefCounted = _world.guilds
	assert_almost_eq(guilds.welcome(lise, "woodcutter", 0.1, _world), -0.3, 0.0001)
	assert_almost_eq(guilds.welcome(elsie, "woodcutter", 0.1, _world), 0.2, 0.0001)
	assert_almost_eq(guilds.welcome(lise, "woodcutter", 0.9, _world), 0.2, 0.0001)
	assert_almost_eq(guilds.welcome(elsie, "woodcutter", 0.9, _world), 0.4, 0.0001)
	assert_eq(guilds.welcome(lise, "builder", 0.9, _world), 0.0)


func test_clients_and_the_brain_hear_of_it_and_it_is_saved() -> void:
	_form()
	assert_eq(
		Messages.villager_detail(_world, "m", "oskar")["villager"]["guild"],
		"master of the woodcutters' guild"
	)
	assert_eq(
		Messages.villager_detail(_world, "m", "tom")["villager"]["guild"],
		"in the woodcutters' guild"
	)
	assert_does_not_have(Messages.villager_detail(_world, "m", "lise")["villager"], "guild")
	var store := SaveStore.new(DIR)
	assert_true(store.write(_world), store.error)
	var saved := store.read(store.path_for(_world.world_id))
	var loaded := NewWorld.create(_config)
	assert_eq(loaded.restore(saved), "")
	assert_eq(loaded.guilds.masters, {"woodcutter": "oskar"})
	saved.erase("guilds")
	var old := NewWorld.create(_config)
	assert_eq(old.restore(saved), "")
	assert_eq(old.guilds.masters, {})


func test_turned_off_there_are_none() -> void:
	_config["guilds"]["on"] = false
	_make_world()
	_cutters({"ana": 5, "jory": 1, "oskar": 30, "tom": 9})
	for i in 1500:
		_world.step()
	assert_eq(_world.guilds.masters, {})
