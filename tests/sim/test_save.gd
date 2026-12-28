extends GutTest
## Saving a world and loading it into a fresh one.

const Content := preload("res://content.gd")
const Entity := preload("res://entity.gd")
const SaveStore := preload("res://save_store.gd")
const NewWorld := preload("res://new_world.gd")
const Techs := preload("res://techs.gd")
const World := preload("res://world.gd")

const DIR := "user://gut_saves"

var _store: SaveStore


class Critter:
	extends Entity
	var position := Vector3.ZERO
	var age := 0
	var note := ""

	func save_state() -> Dictionary:
		return {"position": [position.x, position.y, position.z], "age": age, "note": note}

	func load_state(state: Dictionary) -> void:
		var p: Array = state["position"]
		position = Vector3(p[0], p[1], p[2])
		age = int(state["age"])
		note = state["note"]


func before_each() -> void:
	_clear()
	_store = SaveStore.new(DIR)


func after_all() -> void:
	_clear()
	DirAccess.remove_absolute(DIR)


func _clear() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))


func _new_world() -> World:
	var world := World.new(Content.load_object("config", "world"))
	world.register_kind("critter", Critter.new)
	return world


func _world_with_critters(ticks: int, count := 20) -> World:
	var world := _new_world()
	var random := RandomNumberGenerator.new()
	random.seed = 7
	for i in count:
		var critter: Critter = world.spawn("critter", "critter_%d" % i)
		critter.position = Vector3(random.randf(), random.randf(), random.randf()) * 60.0
		critter.age = i
		critter.note = 'it\'s "%d" ünï\n' % i
	for i in ticks:
		world.step()
	return world


func _states(world: World) -> Dictionary:
	var states := {}
	for id in world.entities:
		states[id] = [world.entities[id].kind, world.entities[id].save_state()]
	return states


func _execute(world: World, sql: String) -> void:
	var db := _store._open(_store.path_for(world.world_id))
	assert_true(db.query(sql), sql)
	db.close_db()


func test_load_into_a_fresh_world_is_identical() -> void:
	var world := _world_with_critters(75)
	assert_true(_store.write(world), _store.error)
	assert_eq(_store.find_saves(), PackedStringArray([_store.path_for(world.world_id)]))

	var loaded := _new_world()
	assert_eq(loaded.restore(_store.read(_store.find_saves()[0])), "")
	assert_eq(loaded.tick, 75)
	assert_eq(loaded.world_id, world.world_id)
	assert_eq(loaded.entities.keys(), world.entities.keys(), "same entities in the same order")
	assert_eq_deep(_states(loaded), _states(world))


func test_saving_again_replaces_the_old_state() -> void:
	var world := _world_with_critters(1)
	_store.write(world)
	world.entities.erase("critter_3")
	world.step()
	assert_true(_store.write(world), _store.error)
	var saved := _store.read(_store.path_for(world.world_id))
	assert_eq(saved["tick"], 2)
	assert_eq(saved["entities"].size(), 19)


func test_save_format_v6() -> void:
	var world := _world_with_critters(5, 1)
	world.relationships.load_rows([["ana", "tom", -0.4]])
	world.stores.load_rows([["wood", 7, 2]])
	world.chronicle.add(4, "The storehouse was finished")
	_store.write(world)
	var db := _store._open(_store.path_for(world.world_id))
	db.query(
		(
			"SELECT key, value, typeof(value) AS type FROM meta "
			+ "WHERE key != 'weather' ORDER BY key"
		)  # rolled, see test_weather.gd
	)
	assert_eq_deep(
		db.query_result,
		[
			{"key": "carts", "value": "{}", "type": "text"},
			{
				"key": "debts",
				"value": '{"loans":[],"off":{},"season":0,"worked":{}}',
				"type": "text"
			},
			{
				"key": "eras",
				"value": '{"current":"medieval","due":false,"until":0}',
				"type": "text"
			},
			{"key": "family_numbers", "value": "{}", "type": "text"},
			{"key": "farewells", "value": "[]", "type": "text"},
			{
				"key": "favor",
				"value": '{"disaster":-99999,"families":{},"favorite":"","help":0.0,"told":false}',
				"type": "text"
			},
			{
				"key": "feuds",
				"value": '{"families":{},"feuding":[],"flared_day":-1,"people":{}}',
				"type": "text"
			},
			{"key": "finds", "value": "[]", "type": "text"},
			{"key": "floods", "value": '{"cells":[],"rained":"","until":0}', "type": "text"},
			{
				"key": "food_year",
				"value": '{"days":[],"today":{"crops":0,"lost":0,"wild":0},"told":-1}',
				"type": "text"
			},
			{
				"key": "geese",
				"value":
				(
					'{"calm_until":0,"nest":[],"since_day":0,"stash":{},'
					+ '"theft_days":[],"told_season":-1,"treasures":[],"visiting":""}'
				),
				"type": "text"
			},
			{"key": "ground", "value": "{}", "type": "text"},
			{"key": "guilds", "value": "{}", "type": "text"},
			{"key": "has_starting_stock", "value": "0", "type": "text"},
			{"key": "is_outbreak", "value": "0", "type": "text"},
			{"key": "lantern_boats", "value": "{}", "type": "text"},
			{"key": "last_bark_day", "value": "-99", "type": "text"},
			{
				"key": "letters",
				"value":
				'{"bad_days":{},"count":0,"kept":[],"last_day":-99,"last_writer":"","reasons":[]}',
				"type": "text"
			},
			{"key": "mistakes", "value": "[]", "type": "text"},
			{"key": "newcomers", "value": '{"came":0,"due_day":-1,"last_day":-99}', "type": "text"},
			{
				"key": "omens",
				"value": '{"from":-1,"seen":[],"told":false,"until":-1}',
				"type": "text"
			},
			{
				"key": "planting",
				"value": '{"at_first":{},"last_day":{},"minutes":{},"told":-1,"young":[]}',
				"type": "text"
			},
			{
				"key": "powers",
				"value": '{"bringing":[],"count":0,"gifts":[],"thanked":{},"thanked_day":-1}',
				"type": "text"
			},
			{"key": "reputation", "value": '{"scores":{},"today":{}}', "type": "text"},
			{"key": "requests_made", "value": "0", "type": "text"},
			{"key": "save_version", "value": "12", "type": "text"},
			{
				"key": "seed",
				"value": '{"bad_years":0,"fields":-1,"harvested":0,"normal":0,"ripe":0}',
				"type": "text"
			},
			{"key": "self_build_on", "value": "1", "type": "text"},
			{"key": "self_build_stopped", "value": "{}", "type": "text"},
			{"key": "start", "value": "village", "type": "text"},
			{"key": "studies", "value": "{}", "type": "text"},
			{"key": "taboos", "value": '{"bad":[],"dared":{},"taboos":{}}', "type": "text"},
			{"key": "talks", "value": "{}", "type": "text"},
			{"key": "tech_ideas", "value": "{}", "type": "text"},
			{"key": "tech_ideas_told", "value": "{}", "type": "text"},
			{"key": "terraform", "value": '{"growing":[]}', "type": "text"},
			{"key": "things", "value": "[]", "type": "text"},
			{"key": "tick", "value": "5", "type": "text"},
			{"key": "wanted_buildings", "value": "[]", "type": "text"},
			{
				"key": "water",
				"value": '{"dry":{},"fetching":{},"level":0.7,"low":false}',
				"type": "text"
			},
			{"key": "wilds", "value": "{}", "type": "text"},
			{"key": "world_id", "value": world.world_id, "type": "text"},
		]
	)
	db.query("SELECT id, kind, typeof(data) AS type FROM entities")
	assert_eq_deep(db.query_result, [{"id": "critter_0", "kind": "critter", "type": "text"}])
	db.query("SELECT a, b, score, typeof(score) AS type FROM relationships")
	assert_eq_deep(db.query_result, [{"a": "ana", "b": "tom", "score": -0.4, "type": "real"}])
	db.query("SELECT item, made, used, typeof(made) AS type FROM goods")
	assert_eq_deep(db.query_result, [{"item": "wood", "made": 7, "used": 2, "type": "integer"}])
	db.query("SELECT tick, line, typeof(tick) AS type FROM chronicle")
	assert_eq_deep(
		db.query_result, [{"tick": 4, "line": "The storehouse was finished", "type": "integer"}]
	)
	db.close_db()


func test_interrupted_save_keeps_the_previous_one() -> void:
	var world := _world_with_critters(10)
	_store.write(world)
	var before := _store.read(_store.path_for(world.world_id))

	world.entities.clear()
	world.step()
	var db := _store._open(_store.path_for(world.world_id))
	assert_true(db.query("BEGIN IMMEDIATE"))
	assert_true(_store._write_rows(db, world))
	db.close_db()  # stopped before COMMIT

	assert_eq_deep(_store.read(_store.path_for(world.world_id)), before)


func test_load_never_moves_the_tick_backward() -> void:
	var world := _world_with_critters(10)
	_store.write(world)
	var saved := _store.read(_store.path_for(world.world_id))
	world.step()
	assert_ne(world.restore(saved), "")
	assert_eq(world.tick, 11)
	assert_eq(world.entities.size(), 20)


func test_save_never_moves_the_tick_backward() -> void:
	var world := _world_with_critters(10)
	_store.write(world)
	var older := _new_world()
	older.world_id = world.world_id
	assert_false(_store.write(older))
	assert_string_contains(_store.error, "ahead")
	assert_eq(_store.read(_store.path_for(world.world_id))["tick"], 10)


func test_unknown_kind_is_refused() -> void:
	var world := _world_with_critters(1, 1)
	_store.write(world)
	var plain := World.new(Content.load_object("config", "world"))
	assert_string_contains(plain.restore(_store.read(_store.find_saves()[0])), "critter")
	assert_eq(plain.tick, 0)


func test_other_save_version_is_refused() -> void:
	var world := _world_with_critters(1, 1)
	_store.write(world)
	_execute(world, "UPDATE meta SET value = '13' WHERE key = 'save_version'")
	assert_eq(_store.read(_store.path_for(world.world_id)), {})
	assert_string_contains(_store.error, "save version 13")


func test_a_v1_save_loads_and_is_saved_as_v12() -> void:
	var world := _world_with_critters(5)
	_store.write(world)
	# As the last build before relationships left it.
	_execute(world, "DROP TABLE relationships")
	_execute(world, "DROP TABLE goods")
	_execute(world, "UPDATE meta SET value = '1' WHERE key = 'save_version'")
	var path := _store.path_for(world.world_id)
	var loaded := _new_world()
	assert_eq(loaded.restore(_store.read(path)), "")
	assert_eq(loaded.tick, 5)
	assert_eq_deep(_states(loaded), _states(world))
	assert_eq(loaded.relationships.save_rows(), [])

	loaded.step()
	loaded.relationships.load_rows([["ana", "tom", 0.25]])
	assert_true(_store.write(loaded), _store.error)
	var again := _new_world()
	assert_eq(again.restore(_store.read(path)), "")
	assert_eq(again.relationships.save_rows(), [["ana", "tom", 0.25]])


func test_a_v2_save_starts_everyone_on_the_usual_trust_and_fear() -> void:
	var config := Content.load_object("config", "world")
	var world := NewWorld.create(config)
	assert_eq(NewWorld.populate(world), "")
	world.entities["tom"].set_trust(0.9)
	assert_true(_store.write(world), _store.error)
	# As the last build before trust left it.
	for field: String in ["trust", "fear", "pace", "considering"]:
		_execute(
			world,
			"UPDATE entities SET data = json_remove(data, '$.%s') WHERE kind = 'villager'" % field
		)
	_execute(world, "UPDATE meta SET value = '2' WHERE key = 'save_version'")
	var path := _store.path_for(world.world_id)
	assert_does_not_have(_store.read(path)["entities"][-1]["state"], "trust")
	var loaded := NewWorld.create(config)
	assert_eq(loaded.restore(_store.read(path)), "")
	var tom: RefCounted = loaded.entities["tom"]
	assert_almost_eq(tom.trust, config["pushback"]["start_trust"], 0.0001)
	assert_almost_eq(tom.fear, config["pushback"]["start_fear"], 0.0001)
	assert_eq([tom.pace, tom.considering], [1.0, {}])

	tom.set_trust(0.25)
	assert_true(_store.write(loaded), _store.error)
	var again := NewWorld.create(config)
	assert_eq(again.restore(_store.read(path)), "")
	assert_eq(again.entities["tom"].trust, 0.25)


func test_a_v3_save_starts_every_store_empty() -> void:
	var config := Content.load_object("config", "world")
	var world := NewWorld.create(config)
	assert_eq(NewWorld.populate(world), "")
	world.entities["food_store"].stock.clear()
	assert_true(_store.write(world), _store.error)
	# As the last build before goods left it.
	_execute(world, "DROP TABLE goods")
	for field: String in ["stores", "stock", "carrying", "reserved"]:
		_execute(world, "UPDATE entities SET data = json_remove(data, '$.%s')" % field)
	_execute(world, "DELETE FROM meta WHERE key = 'has_starting_stock'")
	_execute(world, "UPDATE meta SET value = '3' WHERE key = 'save_version'")
	var path := _store.path_for(world.world_id)
	var saved := _store.read(path)
	assert_does_not_have(saved["entities"][0]["state"], "stock")
	NewWorld.upgrade(saved)
	var loaded := NewWorld.create(config)
	assert_eq(loaded.restore(saved), "")
	assert_eq_deep(_states(loaded), _states(world))
	assert_true(loaded.entities["food_store"].is_store)
	assert_eq(loaded.stores.totals(loaded), {})

	var tom: RefCounted = loaded.entities["tom"]
	loaded.stores.make(tom, "wood", 3)
	assert_true(_store.write(loaded), _store.error)
	saved = _store.read(path)
	saved["entities"][0]["state"]["stores"] = true
	NewWorld.upgrade(saved)
	assert_true(saved["entities"][0]["state"]["stores"], "only what the save doesn't say")
	var again := NewWorld.create(config)
	assert_eq(again.restore(saved), "")
	assert_eq(again.entities["tom"].carrying, {"wood": 3})
	assert_eq(again.stores.made, {"wood": 3})

	# It never had the food that worlds start with, so it gets that, once.
	for i in 2:
		assert_eq(NewWorld.add_new_places(again), "")
		assert_eq(again.stores.totals(again), {"food": 90})
	assert_eq(again.stores.made, {"wood": 3, "food": 90})
	assert_true(_store.write(again), _store.error)
	again.entities["food_store"].stock.clear()
	var later := NewWorld.create(config)
	assert_eq(later.restore(_store.read(path)), "")
	later.entities["food_store"].stock.clear()
	assert_eq(NewWorld.add_new_places(later), "")
	assert_eq(later.stores.totals(later), {}, "not again after a restart")


func test_a_v5_save_starts_the_chronicle_empty() -> void:
	var world := _world_with_critters(5)
	world.chronicle.add(3, "The storehouse was finished")
	assert_true(_store.write(world), _store.error)
	# As the last build before the chronicle left it.
	_execute(world, "DROP TABLE chronicle")
	_execute(world, "UPDATE meta SET value = '5' WHERE key = 'save_version'")
	var path := _store.path_for(world.world_id)
	var loaded := _new_world()
	assert_eq(loaded.restore(_store.read(path)), "")
	assert_eq([loaded.tick, loaded.chronicle.save_rows()], [5, []])
	assert_eq_deep(_states(loaded), _states(world))

	loaded.chronicle.add(4, "Ana and Tom talked: the rain")
	loaded.step()
	assert_true(_store.write(loaded), _store.error)
	var again := _new_world()
	assert_eq(again.restore(_store.read(path)), "")
	assert_eq(again.chronicle.save_rows(), [[4, "Ana and Tom talked: the rain"]])


func test_a_v6_save_gets_the_first_families() -> void:
	var config := Content.load_object("config", "world")
	var world := NewWorld.create(config)
	assert_eq(NewWorld.populate(world), "")
	assert_true(_store.write(world), _store.error)
	# As the last build before families left it: an age that never changed.
	_execute(world, "DROP TABLE stages")
	for field: String in ["birth_tick", "parents"]:
		_execute(world, "UPDATE entities SET data = json_remove(data, '$.%s')" % field)
	_execute(
		world, "UPDATE entities SET data = json_set(data, '$.age', 40) WHERE kind = 'villager'"
	)
	_execute(world, "UPDATE entities SET data = json_set(data, '$.age', 6) WHERE id = 'elsie'")
	_execute(world, "UPDATE meta SET value = '6' WHERE key = 'save_version'")
	var path := _store.path_for(world.world_id)
	var saved := _store.read(path)
	assert_does_not_have(saved, "stages")
	NewWorld.upgrade(saved)
	var loaded := NewWorld.create(config)
	assert_eq(loaded.restore(saved), "")
	var elsie: RefCounted = loaded.entities["elsie"]
	assert_eq([elsie.age, elsie.birth_tick], [6.0, -6 * 10 * 1440])
	assert_eq(elsie.parents, ["tom", "mira"] as Array[String])
	assert_eq(loaded.entities["oskar"].parents, ["hanne"] as Array[String])
	assert_eq(loaded.entities["jory"].parents, ["ana"] as Array[String])
	var couples := [["lise", "oskar", "married"], ["mira", "tom", "married"]]
	assert_eq(loaded.relationships.save_stage_rows(), couples)

	# What's saved from now on is kept, also if it's no longer what content/ says.
	loaded.relationships.set_stage("mira", "tom", "")
	assert_true(_store.write(loaded), _store.error)
	saved = _store.read(path)
	NewWorld.upgrade(saved)
	var again := NewWorld.create(config)
	assert_eq(again.restore(saved), "")
	assert_eq(again.relationships.save_stage_rows(), [couples[0]])
	assert_eq_deep(_states(again), _states(loaded))
	assert_eq(again.entities["elsie"].age, 6.0)


func test_incomplete_save_is_refused() -> void:
	var world := _world_with_critters(1, 1)
	_store.write(world)
	_execute(world, "DELETE FROM meta WHERE key = 'tick'")
	assert_eq(_store.read(_store.path_for(world.world_id)), {})
	assert_string_contains(_store.error, "incomplete")


func test_no_saves_in_a_missing_or_empty_folder() -> void:
	assert_eq(SaveStore.new("user://gut_no_such_folder").find_saves().size(), 0)
	FileAccess.open(DIR.path_join("unfinished.sqlite"), FileAccess.WRITE).close()
	assert_eq(_store.find_saves().size(), 0, "an empty file isn't a save")


func test_a_v4_save_moves_what_villagers_asked_for_to_the_board() -> void:
	var config := Content.load_object("config", "world")
	var world := NewWorld.create(config)
	assert_eq(NewWorld.populate(world), "")
	assert_true(_store.write(world), _store.error)
	# As the last build before the board left it.
	_execute(world, "DROP TABLE requests")
	_execute(world, "DELETE FROM meta WHERE key = 'requests_made'")
	_execute(world, "UPDATE entities SET data = json_set(data, '$.proposal', json('{}'))")
	var asked := '{"building":"drying_rack","near":"well","reason":"It rots.","day":0,"count":0}'
	_execute(
		world,
		(
			"UPDATE entities SET data = json_set(data, '$.proposal', json('%s')) WHERE id = 'tom'"
			% asked
		)
	)
	_execute(world, "UPDATE meta SET value = '4' WHERE key = 'save_version'")
	var path := _store.path_for(world.world_id)
	var loaded := NewWorld.create(config)
	assert_eq(loaded.restore(_store.read(path)), "")
	var expected := {
		"id": "request-1",
		"kind": "building",
		"title": "A drying rack",
		"reason": "It rots.",
		"askers": [{"villager_id": "tom", "name": "Tom Holt"}],
		"status": "open",
		"building": "drying_rack",
		"near": "well",
		"day": 0,
		"count": 0,
	}
	assert_eq_deep(loaded.requests.board, [expected] as Array[Dictionary])
	assert_eq(loaded.requests.made, 1)

	assert_true(_store.write(loaded), _store.error)
	var again := NewWorld.create(config)
	assert_eq(again.restore(_store.read(path)), "")
	assert_eq_deep(again.requests.board, loaded.requests.board)


func test_a_v10_save_starts_the_history_and_the_news_empty() -> void:
	var world := _world_with_critters(5)
	world.chronicle.keep(3, "wedding", "Mira and Tom got married", ["mira", "tom"])
	world.chronicle.add_news(4, "There was a wedding.")
	assert_true(_store.write(world), _store.error)
	# As the last build before the history left it.
	_execute(world, "DROP TABLE history")
	_execute(world, "DROP TABLE news")
	_execute(world, "UPDATE meta SET value = '10' WHERE key = 'save_version'")
	var path := _store.path_for(world.world_id)
	var loaded := _new_world()
	assert_eq(loaded.restore(_store.read(path)), "")
	assert_eq([loaded.chronicle.history, loaded.chronicle.news], [[], []])
	assert_eq(loaded.chronicle.save_rows(), world.chronicle.save_rows())

	loaded.chronicle.keep(5, "birth", "Pip Holt was born", ["pip"])
	loaded.chronicle.add_news(5, "A child was born.")
	loaded.step()
	assert_true(_store.write(loaded), _store.error)
	var again := _new_world()
	assert_eq(again.restore(_store.read(path)), "")
	assert_eq(again.chronicle.history, loaded.chronicle.history)
	assert_eq(again.chronicle.news, loaded.chronicle.news)


func test_a_v11_save_knows_no_techs_and_then_keeps_them() -> void:
	var world := _world_with_critters(5)
	assert_true(_store.write(world), _store.error)
	# As the last build before techs.
	_execute(world, "DROP TABLE techs")
	_execute(world, "UPDATE meta SET value = '11' WHERE key = 'save_version'")
	var path := _store.path_for(world.world_id)
	var loaded := _new_world()
	assert_eq(loaded.restore(_store.read(path)), "")
	assert_eq([loaded.techs.known, loaded.techs.progress], [{}, {}])

	loaded.techs.add_points("carpentry", 1.0 / 3.0, loaded)
	loaded.techs.add_points("pottery", Techs.tech("pottery")["cost"], loaded)
	loaded.step()
	assert_true(_store.write(loaded), _store.error)
	var again := _new_world()
	assert_eq(again.restore(_store.read(path)), "")
	assert_eq(again.techs.known, {"pottery": 5})
	assert_eq(again.techs.progress, loaded.techs.progress)
	assert_eq(again.techs.progress["carpentry"], 0.328125, "kept in steps of 1/64")
