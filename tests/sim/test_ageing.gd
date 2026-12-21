extends GutTest
## Birthdays, and who belongs to whom (decisions 0039 and 0040).

const Content := preload("res://content.gd")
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
	assert_eq(world.entities["elsie"].birth_season, -6)


func test_a_new_season_makes_everyone_a_year_older() -> void:
	var world := _world(1)
	_run(world, SEASON - 1)
	assert_eq([_ages(world), _birthdays.size()], [[6, 62, 19], 0], "the last minute of spring")
	_run(world, 1)
	assert_eq(_ages(world), [7, 63, 20])
	assert_eq(_birthdays.size(), 8, "each of them once")
	_run(world, SEASON)
	assert_eq(_ages(world), [8, 64, 21])


func test_a_birthday_can_make_an_adult() -> void:
	var config := _config(1)
	var world := _world(1)
	var elsie: RefCounted = world.entities["elsie"]
	world.ageing.set_age(elsie, 15, world)
	assert_eq(elsie.life_stage(config["life_stages"]), "child")
	_run(world, SEASON)
	assert_eq([elsie.age, elsie.life_stage(config["life_stages"])], [16, "adult"])


func test_at_half_a_year_a_season_a_birthday_comes_every_other_one() -> void:
	var world := _world(0.5)
	assert_eq(_ages(world), [6, 62, 19])
	_run(world, SEASON)
	assert_eq([_ages(world), _birthdays.size()], [[6, 62, 19], 0])
	_run(world, SEASON)
	assert_eq([_ages(world), _birthdays.size()], [[7, 63, 20], 8])


func test_tuning_the_rate_changes_nobodys_age_in_a_saved_world() -> void:
	var world := _world(1)
	_run(world, SEASON)
	var store := SaveStore.new(DIR)
	assert_true(store.write(world), store.error)
	var loaded := NewWorld.create(_config(0.5))
	assert_eq(loaded.restore(store.read(store.path_for(world.world_id))), "")
	assert_eq(_ages(loaded), [7, 63, 20])
	_run(loaded, 2 * SEASON)
	assert_eq(_ages(loaded), [8, 64, 21], "half as fast from here on")


func test_the_first_families() -> void:
	var world := _world(1)
	var bonds := world.relationships
	assert_eq(world.entities["elsie"].parents, ["tom", "mira"] as Array[String])
	assert_eq([bonds.partner_of("tom"), bonds.stage_of("tom")], ["mira", "married"])
	assert_eq([bonds.partner_of("oskar"), bonds.partner_of("lise")], ["lise", "oskar"])
	assert_eq([bonds.partner_of("ana"), bonds.stage_of("ana")], ["", ""], "widowed")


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


func _run(world: World, ticks: int) -> void:
	for i in ticks:
		world.step()


func _ages(world: World) -> Array:
	return ["elsie", "hanne", "jory"].map(func(id: String) -> int: return world.entities[id].age)
