extends RefCounted
## Reads and writes a world's SQLite save, format v5 (decision 0009):
##   meta(key, value)          save_version, world_id, tick, has_starting_stock,
##                             requests_made, self_build_on
##   entities(id, kind, data)  data is the entity's state as JSON
##   relationships(a, b, score)  pairs of villagers whose score has changed, a < b
##   goods(item, made, used)   how many of each item there have ever been
##   requests(id, data)        the request board, each request as JSON (requests.gd)
##
## v1 (before #112) had no relationships, and in v2 (before #115) villagers had no
## trust or fear, so they start with those from the world settings. In v3 (before
## #186) there were no goods, so every store starts empty. In v4 (before #246) the
## buildings that villagers asked for were part of the villagers, and move to the board.
## In v5 (before #249) there was no chronicle, so it starts empty.
## In v6 (before #286) villagers had an age that stayed the same, and no parents or partners.
## In v10 (before #291) there was no history and no news, so both start empty.
## In v11 (before #310) there were no techs, so the village knows none.
## All still load, and the next save turns the file into v12.
##
## Every save is one transaction, so an interrupted save leaves the previous
## one intact. Changing the format needs a migration and an old-save test.

const Requests := preload("res://requests.gd")

const SAVE_VERSION := 12

## Older versions this build can load.
const READABLE_VERSIONS := [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]

const DEFAULT_DIR := "user://saves"
const EXTENSION := "sqlite"
const SQLITE_EXTENSION := "res://addons/godot-sqlite/gdsqlite.gdextension"

## Why the last call failed, or empty if it worked.
var error := ""

var _dir: String


func _init(dir := DEFAULT_DIR) -> void:
	_dir = dir


func path_for(world_id: String) -> String:
	return _dir.path_join("%s.%s" % [world_id, EXTENSION])


## Paths of the saves in the folder. An empty file is a first save that never
## finished, so it holds no world and doesn't count.
func find_saves() -> PackedStringArray:
	var saves := PackedStringArray()
	if not DirAccess.dir_exists_absolute(_dir):
		return saves
	for file in DirAccess.get_files_at(_dir):
		var path := _dir.path_join(file)
		if file.get_extension() == EXTENSION and not _is_empty(path):
			saves.append(path)
	return saves


## Saves the world. On failure the previous save is unchanged.
func write(world: RefCounted) -> bool:
	error = ""
	if DirAccess.make_dir_recursive_absolute(_dir) != OK:
		error = "can't create save folder %s" % _dir
		return false
	var db := _open(path_for(world.world_id))
	if db == null:
		return false
	var ok := _run(db, "BEGIN IMMEDIATE") and _write_rows(db, world) and _run(db, "COMMIT")
	# Closing an open transaction rolls it back.
	db.close_db()
	return ok


## Returns {world_id, tick, entities: [{id, kind, state}], relationships: [[a, b,
## score]],
## goods: [[item, made, used]], has_starting_stock, requests, requests_made,
## chronicle: [[tick, line]], dead (see deaths.gd), courting (see courting.gd),
## births (see births.gd), history, news (see chronicle.gd)}, and since v7
## stages: [[a, b, stage]], or an empty
## Dictionary with `error` set.
func read(path: String) -> Dictionary:
	error = ""
	var db := _open(path)
	if db == null:
		return {}
	var saved := _read_rows(db)
	db.close_db()
	if saved.is_empty():
		error = "%s: %s" % [path, error]
	return saved


func _write_rows(db: Object, world: RefCounted) -> bool:
	if not (
		_run(db, "CREATE TABLE IF NOT EXISTS meta(key TEXT PRIMARY KEY, value TEXT)")
		and _run(
			db, "CREATE TABLE IF NOT EXISTS entities(id TEXT PRIMARY KEY, kind TEXT, data TEXT)"
		)
		and _run(
			db,
			(
				"CREATE TABLE IF NOT EXISTS relationships"
				+ "(a TEXT, b TEXT, score REAL, PRIMARY KEY (a, b))"
			)
		)
		and _run(
			db,
			"CREATE TABLE IF NOT EXISTS goods(item TEXT PRIMARY KEY, made INTEGER, used INTEGER)"
		)
		and _run(db, "CREATE TABLE IF NOT EXISTS requests(id TEXT PRIMARY KEY, data TEXT)")
		and _run(
			db, "CREATE TABLE IF NOT EXISTS stages(a TEXT PRIMARY KEY, b TEXT UNIQUE, stage TEXT)"
		)
		and _run(db, "CREATE TABLE IF NOT EXISTS dead(id TEXT PRIMARY KEY, data TEXT)")
		and _run(db, "CREATE TABLE IF NOT EXISTS births(data TEXT)")
		and _run(db, "CREATE TABLE IF NOT EXISTS courting(what TEXT, ids TEXT, number INTEGER)")
		and _run(db, "CREATE TABLE IF NOT EXISTS chronicle(tick INTEGER, line TEXT)")
		and _run(db, "CREATE TABLE IF NOT EXISTS history(data TEXT)")
		and _run(db, "CREATE TABLE IF NOT EXISTS news(data TEXT)")
		and _run(db, "CREATE TABLE IF NOT EXISTS techs(data TEXT)")
		and _run(db, "SELECT value FROM meta WHERE key = 'tick'")
	):
		return false
	var previous: Array = db.query_result
	if not previous.is_empty() and int(previous[0]["value"]) > world.tick:
		error = "the save is at tick %s, ahead of tick %d" % [previous[0]["value"], world.tick]
		return false

	var meta := {"save_version": SAVE_VERSION, "world_id": world.world_id, "tick": world.tick}
	meta["has_starting_stock"] = int(world.stores.has_starting_stock)
	meta["start"] = world.start
	meta["requests_made"] = world.requests.made
	meta["self_build_on"] = int(world.self_build.is_on)
	meta["seed"] = JSON.stringify(world.farming.save_seed())
	meta["eras"] = JSON.stringify(world.eras.save_state(), "", true, true)
	meta["reputation"] = JSON.stringify(world.reputation.save_state(), "", true, true)
	meta["feuds"] = JSON.stringify(world.feuds.save_state(), "", true, true)
	meta["weather"] = JSON.stringify(world.weather.save_state(), "", true, true)
	meta["ground"] = JSON.stringify(world.ground.save_state(), "", true, true)
	meta["floods"] = JSON.stringify(world.floods.save_state())
	meta["taboos"] = JSON.stringify(world.taboos.save_state())
	meta["mistakes"] = JSON.stringify(world.mistakes.save_rows())
	meta["finds"] = JSON.stringify(world.tide.save_rows())
	meta["geese"] = JSON.stringify(world.geese.save_state(), "", true, true)
	meta["last_bark_day"] = world.pets.last_bark_day
	meta["things"] = JSON.stringify(world.belongings.save_rows())
	meta["debts"] = JSON.stringify(world.debts.save_state())
	meta["newcomers"] = JSON.stringify(world.newcomers.save_state())
	meta["food_year"] = JSON.stringify(world.food_year.save_state(world))
	meta["water"] = JSON.stringify(world.water.save_state(), "", true, true)
	meta["favor"] = JSON.stringify(world.favor.save_state(), "", true, true)
	meta["powers"] = JSON.stringify(world.powers.save_state(), "", true, true)
	meta["tech_ideas"] = JSON.stringify(world.techs.idea_seasons, "", true, true)
	meta["tech_ideas_told"] = JSON.stringify(world.techs.ideas_told, "", true, true)
	meta["omens"] = JSON.stringify(world.omens.save_state(), "", true, true)
	meta["family_numbers"] = JSON.stringify(world.family_numbers, "", true, true)
	meta["farewells"] = JSON.stringify(world.farewells.save_state(), "", true, true)
	meta["lantern_boats"] = JSON.stringify(world.lantern_boats.save_state(), "", true, true)
	meta["letters"] = JSON.stringify(world.letters.save_state(), "", true, true)
	meta["planting"] = JSON.stringify(world.planting.save_state(), "", true, true)
	meta["terraform"] = JSON.stringify(world.terraform.save_state(), "", true, true)
	meta["guilds"] = JSON.stringify(world.guilds.masters)
	meta["is_outbreak"] = int(world.sickness.is_outbreak)
	meta["self_build_stopped"] = JSON.stringify(world.self_build.stopped)
	meta["studies"] = JSON.stringify(world.studies.save_state(), "", true, true)
	meta["talks"] = JSON.stringify(world.talks.save_state(), "", true, true)
	meta["wanted_buildings"] = JSON.stringify(world.self_build.wanted)
	meta["wilds"] = JSON.stringify(world.wilds.save_state(), "", true, true)
	meta["carts"] = JSON.stringify(world.carts.save_state(), "", true, true)
	for key: String in meta:
		if not _run(db, "INSERT OR REPLACE INTO meta VALUES (?, ?)", [key, str(meta[key])]):
			return false
	if not _run(db, "DELETE FROM entities"):
		return false
	for id: String in world.entities:
		var entity: RefCounted = world.entities[id]
		var data := JSON.stringify(entity.save_state(), "", true, true)
		if not _run(db, "INSERT INTO entities VALUES (?, ?, ?)", [id, entity.kind, data]):
			return false
	return (
		_write_relationships(db, world)
		and _write_goods(db, world)
		and _write_requests(db, world)
		and _write_chronicle(db, world)
	)


func _write_relationships(db: Object, world: RefCounted) -> bool:
	if not _run(db, "DELETE FROM relationships"):
		return false
	for row: Array in world.relationships.save_rows():
		if not _run(db, "INSERT INTO relationships VALUES (?, ?, ?)", row):
			return false
	if not _run(db, "DELETE FROM stages"):
		return false
	for row: Array in world.relationships.save_stage_rows():
		if not _run(db, "INSERT INTO stages VALUES (?, ?, ?)", row):
			return false
	return (
		_write_dead(db, world)
		and _write_courting(db, world)
		and _write_json(db, "births", world.births.save_rows())
	)


func _write_courting(db: Object, world: RefCounted) -> bool:
	if not _run(db, "DELETE FROM courting"):
		return false
	for row: Array in world.courting.save_rows():
		if not _run(db, "INSERT INTO courting VALUES (?, ?, ?)", row):
			return false
	return true


## For a table with a Dictionary in each row, as _read_json() reads it.
func _write_json(db: Object, table: String, rows: Array) -> bool:
	if not _run(db, "DELETE FROM %s" % table):
		return false
	for row: Dictionary in rows:
		var data := JSON.stringify(row, "", true, true)
		if not _run(db, "INSERT INTO %s VALUES (?)" % table, [data]):
			return false
	return true


func _write_dead(db: Object, world: RefCounted) -> bool:
	if not _run(db, "DELETE FROM dead"):
		return false
	for one: Dictionary in world.deaths.save_rows():
		var data := JSON.stringify(one, "", true, true)
		if not _run(db, "INSERT INTO dead VALUES (?, ?)", [one["id"], data]):
			return false
	return true


func _write_goods(db: Object, world: RefCounted) -> bool:
	if not _run(db, "DELETE FROM goods"):
		return false
	for row: Array in world.stores.save_rows():
		if not _run(db, "INSERT INTO goods VALUES (?, ?, ?)", row):
			return false
	return true


func _write_requests(db: Object, world: RefCounted) -> bool:
	if not _run(db, "DELETE FROM requests"):
		return false
	for request: Dictionary in world.requests.save_rows():
		var data := JSON.stringify(request, "", true, true)
		if not _run(db, "INSERT INTO requests VALUES (?, ?)", [request["id"], data]):
			return false
	return true


func _write_chronicle(db: Object, world: RefCounted) -> bool:
	if not _run(db, "DELETE FROM chronicle"):
		return false
	for row: Array in world.chronicle.save_rows():
		if not _run(db, "INSERT INTO chronicle VALUES (?, ?)", row):
			return false
	return (
		_write_json(db, "history", world.chronicle.history)
		and _write_json(db, "news", world.chronicle.news)
		and _write_json(db, "techs", world.techs.save_rows())
	)


func _read_rows(db: Object) -> Dictionary:
	if not _run(db, "SELECT key, value FROM meta"):
		return {}
	var meta := {}
	for row: Dictionary in db.query_result:
		meta[row["key"]] = row["value"]
	if not meta.has_all(["save_version", "world_id", "tick"]):
		error = "incomplete save"
		return {}
	var version := int(meta["save_version"])
	if version not in READABLE_VERSIONS:
		error = "save version %s, but this build reads %d" % [meta["save_version"], SAVE_VERSION]
		return {}

	var rows := _read_entities(db)
	var relationships := _read_relationships(db) if version >= 2 else []
	var goods := _read_goods(db) if version >= 4 else []
	var requests := _read_requests(db) if version >= 5 else Requests.from_proposals(rows)
	var chronicle := _read_chronicle(db) if version >= 6 else []
	var families := _read_stages(db) if version >= 7 else {}
	var dead := _read_json(db, "dead") if version >= 8 else []
	var courting := _read_courting(db) if version >= 9 else []
	var births := _read_json(db, "births") if version >= 10 else []
	var history := _read_json(db, "history") if version >= 11 else []
	var news := _read_json(db, "news") if version >= 11 else []
	var techs := _read_json(db, "techs") if version >= 12 else []
	if not error.is_empty():
		return {}
	var saved := {
		"world_id": meta["world_id"],
		"tick": int(meta["tick"]),
		"entities": rows,
		"relationships": relationships,
		"goods": goods,
		"has_starting_stock": meta.get("has_starting_stock", "0") == "1",  # new in #196
		"requests": requests,
		"requests_made": int(meta.get("requests_made", requests.size())),
		"chronicle": chronicle,
		"history": history,
		"news": news,
		"techs": techs,
		"dead": dead,
		"courting": courting,
		"births": births,
	}
	saved.merge(families)
	saved["seed"] = JSON.parse_string(meta.get("seed", "{}"))  # new in #318
	saved["eras"] = JSON.parse_string(meta.get("eras", "{}"))  # new in #312
	saved["reputation"] = JSON.parse_string(meta.get("reputation", "{}"))  # new in #338
	saved["feuds"] = JSON.parse_string(meta.get("feuds", "{}"))  # new in #339
	saved["weather"] = JSON.parse_string(meta.get("weather", "{}"))  # new in #344
	saved["ground"] = JSON.parse_string(meta.get("ground", "{}"))  # new in #381
	saved["floods"] = JSON.parse_string(meta.get("floods", "{}"))  # new in #345
	saved["taboos"] = JSON.parse_string(meta.get("taboos", "{}"))  # these two: new in #342
	saved["mistakes"] = JSON.parse_string(meta.get("mistakes", "[]"))
	saved["finds"] = JSON.parse_string(meta.get("finds", "[]"))  # new in #343
	saved["geese"] = JSON.parse_string(meta.get("geese", "{}"))  # these two: new in #347
	saved["last_bark_day"] = int(meta.get("last_bark_day", "-99"))
	saved["things"] = JSON.parse_string(meta.get("things", "[]"))  # new in #348
	saved["debts"] = JSON.parse_string(meta.get("debts", "{}"))  # new in #349
	saved["newcomers"] = JSON.parse_string(meta.get("newcomers", "{}"))  # new in #356
	saved["food_year"] = JSON.parse_string(meta.get("food_year", "{}"))  # new in #351
	saved["water"] = JSON.parse_string(meta.get("water", "{}"))  # new in #350
	saved["favor"] = JSON.parse_string(meta.get("favor", "{}"))  # new in #327
	saved["powers"] = JSON.parse_string(meta.get("powers", "{}"))  # new in #326
	saved["tech_ideas"] = JSON.parse_string(meta.get("tech_ideas", "{}"))  # new in #311
	saved["tech_ideas_told"] = JSON.parse_string(meta.get("tech_ideas_told", "{}"))  # and in #439
	saved["omens"] = JSON.parse_string(meta.get("omens", "{}"))  # new in #329
	saved["family_numbers"] = JSON.parse_string(meta.get("family_numbers", "{}"))  # new in #533
	saved["farewells"] = JSON.parse_string(meta.get("farewells", "[]"))  # new in #533
	saved["lantern_boats"] = JSON.parse_string(meta.get("lantern_boats", "{}"))  # new in #470
	saved["letters"] = JSON.parse_string(meta.get("letters", "{}"))  # new in #333
	saved["planting"] = JSON.parse_string(meta.get("planting", "{}"))  # new in #351
	saved["start"] = meta.get("start", "village")  # new in #385
	saved["terraform"] = JSON.parse_string(meta.get("terraform", "{}"))  # new in #331
	saved["guilds"] = JSON.parse_string(meta.get("guilds", "{}"))  # new in #340
	saved["is_outbreak"] = meta.get("is_outbreak", "0") == "1"  # new in #317
	saved["wanted_buildings"] = JSON.parse_string(meta.get("wanted_buildings", "[]"))  # new in #706
	saved["wilds"] = JSON.parse_string(meta.get("wilds", "{}"))  # new in #727
	saved["studies"] = JSON.parse_string(meta.get("studies", "{}"))  # new in #733
	saved["talks"] = JSON.parse_string(meta.get("talks", "{}"))  # new in #770
	saved["carts"] = JSON.parse_string(meta.get("carts", "{}"))  # new in #709
	if "self_build_on" in meta:  # new in #302
		saved["self_build_on"] = meta["self_build_on"] == "1"
		saved["self_build_stopped"] = JSON.parse_string(meta.get("self_build_stopped", "{}"))
	return saved


## Sets `error` if they can't be read.
func _read_entities(db: Object) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	# rowid keeps the order the entities were saved in.
	if not _run(db, "SELECT id, kind, data FROM entities ORDER BY rowid"):
		return rows
	for row: Dictionary in db.query_result:
		var json := JSON.new()
		if json.parse(row["data"]) != OK or not json.data is Dictionary:
			error = "entity %s has unreadable data" % row["id"]
			return rows
		rows.append({"id": row["id"], "kind": row["kind"], "state": json.data})
	return rows


## Sets `error` if they can't be read.
func _read_relationships(db: Object) -> Array:
	if not _run(db, "SELECT a, b, score FROM relationships ORDER BY a, b"):
		return []
	return db.query_result.map(
		func(row: Dictionary) -> Array: return [row["a"], row["b"], row["score"]]
	)


## Sets `error` if they can't be read.
func _read_goods(db: Object) -> Array:
	if not _run(db, "SELECT item, made, used FROM goods ORDER BY item"):
		return []
	return db.query_result.map(
		func(row: Dictionary) -> Array: return [row["item"], row["made"], row["used"]]
	)


## What's new in v7. Without it, NewWorld.upgrade() knows that a save is older.
## Sets `error` if it can't be read.
func _read_stages(db: Object) -> Dictionary:
	if not _run(db, "SELECT a, b, stage FROM stages ORDER BY a"):
		return {}
	var rows: Array = db.query_result.map(
		func(row: Dictionary) -> Array: return [row["a"], row["b"], row["stage"]]
	)
	return {"stages": rows}


## Sets `error` if it can't be read.
func _read_courting(db: Object) -> Array:
	if not _run(db, "SELECT what, ids, number FROM courting ORDER BY rowid"):
		return []
	return db.query_result.map(
		func(row: Dictionary) -> Array: return [row["what"], row["ids"], row["number"]]
	)


## A table with a Dictionary in each row. Sets `error` if they can't be read.
func _read_json(db: Object, table: String) -> Array:
	if not _run(db, "SELECT data FROM %s ORDER BY rowid" % table):
		return []
	var rows: Array = db.query_result.map(
		func(row: Dictionary) -> Variant: return JSON.parse_string(row["data"])
	)
	if rows.any(func(one: Variant) -> bool: return not one is Dictionary):
		error = "%s has unreadable data" % table
		return []
	return rows


## Sets `error` if it can't be read.
func _read_chronicle(db: Object) -> Array:
	if not _run(db, "SELECT tick, line FROM chronicle ORDER BY rowid"):
		return []
	return db.query_result.map(func(row: Dictionary) -> Array: return [row["tick"], row["line"]])


## Sets `error` if they can't be read.
func _read_requests(db: Object) -> Array:
	var rows := []
	if not _run(db, "SELECT id, data FROM requests ORDER BY rowid"):
		return rows
	for row: Dictionary in db.query_result:
		var data: Variant = JSON.parse_string(row["data"])
		if not data is Dictionary:
			error = "request %s has unreadable data" % row["id"]
			return []
		rows.append(data)
	return rows


## Runs one statement and records why it failed.
func _run(db: Object, sql: String, bindings := []) -> bool:
	if db.query_with_bindings(sql, bindings):
		return true
	error = db.error_message
	return false


func _open(path: String) -> Object:
	# A project that was never imported has no extension list yet, so Godot
	# hasn't loaded the addon. The class is looked up by name for that reason.
	if not ClassDB.class_exists("SQLite"):
		GDExtensionManager.load_extension(SQLITE_EXTENSION)
	var db: Object = ClassDB.instantiate("SQLite")
	if db == null:
		error = "the godot-sqlite extension didn't load"
		return null
	db.verbosity_level = 0
	db.path = path
	if not db.open_db():
		error = "can't open %s: %s" % [path, db.error_message]
		return null
	return db


func _is_empty(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	return file != null and file.get_length() == 0
