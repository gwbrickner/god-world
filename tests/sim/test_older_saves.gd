extends GutTest
## Saves from before a table was added still load, without what it holds.

const Content := preload("res://content.gd")
const NewWorld := preload("res://new_world.gd")
const SaveStore := preload("res://save_store.gd")

const DIR := "user://gut_older_saves"

## The last version without each table, and all that came after it.
const OLDER := [[7, ["dead", "courting", "births"]], [8, ["courting", "births"]], [9, ["births"]]]


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func test_saves_without_the_newest_tables(params: Array = use_parameters(OLDER)) -> void:
	var config := Content.load_object("config", "world")
	var world := NewWorld.create(config)
	assert_eq(NewWorld.populate(world), "")
	var store := SaveStore.new(DIR)
	assert_true(store.write(world), store.error)
	var path := store.path_for(world.world_id)
	var db := store._open(path)
	for table: String in params[1]:
		assert_true(db.query("DROP TABLE %s" % table))
	assert_true(db.query("UPDATE meta SET value = '%d' WHERE key = 'save_version'" % params[0]))
	db.close_db()

	var saved := store.read(path)
	assert_eq(store.error, "")
	NewWorld.upgrade(saved)
	var loaded := NewWorld.create(config)
	assert_eq(loaded.restore(saved), "")
	assert_eq(loaded.relationships.save_stage_rows(), world.relationships.save_stage_rows())
	loaded.step()
	assert_true(store.write(loaded), store.error)
	saved = store.read(path)
	for table: String in params[1]:
		assert_eq(saved[table], [], table)
