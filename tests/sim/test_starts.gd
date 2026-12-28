extends GutTest
## How a new world begins (#385).

const Content := preload("res://content.gd")
const NewWorld := preload("res://new_world.gd")
const SaveStore := preload("res://save_store.gd")
const Starts := preload("res://starts.gd")
const World := preload("res://world.gd")

const DIR := "user://gut_start_saves"

const NAMES := ["stony_ground", "clay_banks", "ore_slopes", "shoals", "shell_sands"]


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func _new_world() -> World:
	return NewWorld.create(Content.load_object("config", "world"))


func test_a_village_has_every_place_as_before() -> void:
	var world := _new_world()
	assert_eq(NewWorld.populate(world), "")
	assert_eq(world.start, "village")
	assert_eq(world.entities_of("place").size(), 15 + NAMES.size())
	for id: String in NAMES:  # new in #727, only names for what lies or swims anywhere
		assert_false(world.entities[id].wild.is_empty(), id)
	assert_eq(world.entities["food_store"].stock, {"food": 90} as Dictionary[String, int])


func test_every_place_belongs_to_a_start() -> void:
	var listed := []
	for start: Dictionary in Content.load_all("starts"):
		listed.append_array(start["places"])
	for place: Dictionary in Content.load_all("places"):
		assert_has(listed, place["id"])


func test_an_unknown_start_is_refused() -> void:
	assert_eq(
		NewWorld.populate(_new_world(), Content.default_dir(), "moon"),
		"there's no start called moon"
	)


func test_a_world_only_gets_new_places_of_its_own_start() -> void:
	var world := _new_world()
	assert_eq(NewWorld.populate(world), "")
	world.entities.erase("shell_beach")
	assert_eq(NewWorld.add_new_places(world), "")
	assert_has(world.entities, "shell_beach", "it's on the village's list")


func test_a_start_nobody_knows_adds_nothing() -> void:
	var world := _new_world()
	assert_eq(NewWorld.populate(world), "")
	world.start = "lost_file"
	world.entities.erase("food_store")
	assert_eq(NewWorld.add_new_places(world), "")
	assert_push_error("has no such file")
	assert_does_not_have(world.entities, "food_store")


func test_the_save_keeps_the_start_and_an_old_one_is_a_village() -> void:
	var world := _new_world()
	assert_eq(NewWorld.populate(world), "")
	world.start = "shipwreck"
	var store := SaveStore.new(DIR)
	assert_true(store.write(world), store.error)
	var saved := store.read(store.find_saves()[0])
	var again := _new_world()
	assert_eq(again.restore(saved), "")
	assert_eq(again.start, "shipwreck")
	saved.erase("start")
	var old := _new_world()
	assert_eq(old.restore(saved), "")
	assert_eq(old.start, "village")
