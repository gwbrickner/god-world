extends GutTest
## Birthdays, and who belongs to whom (decisions 0039 and 0040).

const Content := preload("res://content.gd")
const Families := preload("res://families.gd")
const NewWorld := preload("res://new_world.gd")
const SaveStore := preload("res://save_store.gd")
const World := preload("res://world.gd")

const DIR := "user://gut_ageing_saves"
const SEASON := 10 * 1440

var _birthdays: Array[String] = []


func before_each() -> void:
	_birthdays.clear()


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func test_everyone_starts_at_the_age_in_content() -> void:
	var world := _world(1)
	assert_eq(_ages(world), [6, 62, 19])
	assert_eq(world.entities["elsie"].birth_tick, -6 * SEASON)


func test_a_new_season_makes_everyone_a_year_older() -> void:
	var world := _world(1)
	_run_to_season(world, 1, -1)
	assert_eq([_ages(world), _birthdays.size()], [[6, 62, 19], 0], "the last minute of spring")
	world.step()
	assert_eq(_ages(world), [7, 63, 20])
	assert_eq(_birthdays.size(), 8, "each of them once")
	_run_to_season(world, 2)
	assert_eq(_ages(world), [8, 64, 21])


func test_a_birthday_can_make_an_adult() -> void:
	var stages: Dictionary = _config(1)["life_stages"]
	var world := _world(1)
	var elsie: RefCounted = world.entities["elsie"]
	elsie.age = 15.0
	assert_eq(elsie.life_stage(stages), "child")
	_run_to_season(world, 1)
	assert_eq([elsie.age, elsie.life_stage(stages)], [16.0, "adult"])


func test_part_of_a_year_a_season_adds_up_to_a_birthday() -> void:
	var world := _world(0.1)
	_run_to_season(world, 9)
	assert_eq([_ages(world), _birthdays.size()], [[6, 62, 19], 0])
	_run_to_season(world, 10)
	assert_eq([_ages(world), _birthdays.size()], [[7, 63, 20], 8])


func test_tuning_the_rate_changes_nobodys_age_in_a_saved_world() -> void:
	var world := _world(1)
	_run_to_season(world, 1)
	var store := SaveStore.new(DIR)
	assert_true(store.write(world), store.error)
	var loaded := NewWorld.create(_config(2))
	assert_eq(loaded.restore(store.read(store.path_for(world.world_id))), "")
	assert_eq(_ages(loaded), [7, 63, 20])
	assert_eq(loaded.entities["elsie"].birth_tick, world.entities["elsie"].birth_tick)
	_run_to_season(loaded, 2)
	assert_eq(_ages(loaded), [9, 65, 22], "twice as fast from here on")


func test_the_first_families() -> void:
	var world := _world(1)
	var bonds := world.relationships
	assert_eq(world.entities["elsie"].parents, ["tom", "mira"] as Array[String])
	assert_eq([bonds.partner_of("tom"), bonds.stage_of("tom")], ["mira", "married"])
	assert_eq([bonds.partner_of("oskar"), bonds.partner_of("lise")], ["lise", "oskar"])
	assert_eq([bonds.partner_of("ana"), bonds.stage_of("ana")], ["", ""], "widowed")


func test_kin_are_named_from_each_side() -> void:
	var world := _world(1)
	var mira := {"villager_id": "mira", "name": "Mira Holt"}
	var tom := {"villager_id": "tom", "name": "Tom Holt"}
	var elsie := {"villager_id": "elsie", "name": "Elsie Holt"}
	var married := {"relation": "partner", "stage": "married"}
	var parent := {"relation": "parent"}
	var child := {"relation": "child"}
	assert_eq_deep(_kin("tom", world), [mira.merged(married), elsie.merged(child)])
	assert_eq_deep(_kin("elsie", world), [mira.merged(parent), tom.merged(parent)])
	world.entities["jory"].parents.assign(["ana", "tom"])
	assert_eq(_kin("elsie", world)[2]["relation"], "sibling", "one shared parent is enough")


func test_a_pair_goes_through_its_stages_together() -> void:
	var bonds := _world(1).relationships
	for stage: String in ["courting", "engaged", "married"]:
		bonds.set_stage("jory", "ana", stage)
		assert_eq([bonds.stage_of("ana"), bonds.stage_of("jory")], [stage, stage])
	bonds.set_stage("ana", "jory", "")
	assert_eq([bonds.partner_of("ana"), bonds.partner_of("jory")], ["", ""])


func _config(years_per_season: float) -> Dictionary:
	var config := Content.load_object("config", "world")
	config["ageing"] = {"years_per_season": years_per_season}
	return config


## Without a routine: only time passes.
func _world(years_per_season: float) -> World:
	var world := NewWorld.create(_config(years_per_season))
	assert_eq(NewWorld.populate(world), "")
	world.routine = null
	world.birthday.connect(
		func(_world: World, villager: RefCounted) -> void: _birthdays.append(villager.id)
	)
	return world


## Until a season starts, counted from 0, or so many ticks later.
func _run_to_season(world: World, season: int, later := 0) -> void:
	var start_minutes := world.calendar.minute_of_day(0)
	while world.tick < season * SEASON - start_minutes + later:
		world.step()


func _ages(world: World) -> Array:
	return ["elsie", "hanne", "jory"].map(
		func(id: String) -> int: return floori(world.entities[id].age)
	)


func _kin(id: String, world: World) -> Array:
	return Families.kin(world.entities[id], world)
