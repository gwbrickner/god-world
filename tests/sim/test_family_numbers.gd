extends GutTest
## Every family has a number for good, and with it a colour (#533).

const Content := preload("res://content.gd")
const Families := preload("res://families.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const SaveStore := preload("res://save_store.gd")
const World := preload("res://world.gd")

const DIR := "user://gut_family_number_saves"
const AT_FIRST := {"fenn": 0, "holt": 1, "reed": 2}

var _world: World


func before_each() -> void:
	_world = NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(_world), "")


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func _numbers() -> Dictionary:
	return Messages.families(_world)["numbers"]


func test_the_first_families_are_numbered_by_name() -> void:
	assert_eq(_numbers(), AT_FIRST)


func test_a_new_family_gets_the_next_number_and_nobody_elses_changes() -> void:
	var stranger: RefCounted = _world.newcomers._welcome(1, 3, null, _world)
	assert_does_not_have(AT_FIRST, stranger.family)
	assert_eq(_numbers(), AT_FIRST.merged({stranger.family: 3}))


func test_a_family_that_has_died_out_keeps_its_number() -> void:
	for villager: RefCounted in _world.entities_of("villager"):
		if villager.family == "fenn":
			_world.deaths.die(villager, "old_age", _world)
	Families.number_all(_world)
	assert_eq(_numbers(), AT_FIRST)


func test_numbers_are_saved_and_an_older_world_gets_them() -> void:
	_world.family_numbers.assign({"reed": 0, "fenn": 1, "holt": 2})
	var store := SaveStore.new(DIR)
	assert_true(store.write(_world), store.error)
	var saved: Dictionary = store.read(store.find_saves()[0])
	var again := NewWorld.create(Content.load_object("config", "world"))
	assert_eq(again.restore(saved), "")
	assert_eq(again.family_numbers, _world.family_numbers)
	saved.erase("family_numbers")
	var older := NewWorld.create(Content.load_object("config", "world"))
	assert_eq(older.restore(saved), "")
	assert_eq(older.family_numbers, AT_FIRST, "as the app had coloured them")
