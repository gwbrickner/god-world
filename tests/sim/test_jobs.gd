extends GutTest
## Who gets which job in the morning (decision 0028, point 3).

const Content := preload("res://content.gd")
const Jobs := preload("res://jobs.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const WORKERS := ["ana", "jory", "lise", "mira", "oskar", "tom"]

var _world: World
var _targets: Dictionary


func before_each() -> void:
	var config := Content.load_object("config", "world")
	config["starting_stock"] = {}
	_targets = config["economy"]["stock_targets"]
	_world = NewWorld.create(config)
	assert_eq(NewWorld.populate(_world), "")


## Everything the village wants, except for some items.
func _fill_stores(but := {}) -> void:
	var stock: Dictionary = _world.entities["food_store"].stock
	for item: String in _targets:
		stock[item] = int(_targets[item]) * 3
	stock.merge(but, true)


func _villager(id: String) -> Villager:
	return _world.entities[id]


func _jobs() -> Array:
	return WORKERS.map(func(id: String) -> String: return _villager(id).job)


func _next_morning() -> void:
	for i in DAY:
		_world.step()


func test_every_adult_gets_a_job_and_nobody_else() -> void:
	_world.step()
	for villager: Villager in _world.entities_of("villager"):
		assert_eq(Jobs.exists(villager.job), villager.id in WORKERS, villager.id)


func test_the_job_goes_to_what_the_village_is_short_of() -> void:
	_fill_stores({"stone": 0})
	_world.step()
	assert_has(_jobs(), "stonecutter")
	assert_does_not_have(_jobs(), "woodcutter")


func test_they_spread_out_when_everything_is_short() -> void:
	_world.step()
	for job: String in ["gatherer", "stonecutter", "woodcutter"]:
		assert_has(_jobs(), job)


func test_jobs_stay_the_same_all_day() -> void:
	_world.step()
	var before := _jobs()
	_fill_stores({"stone": 0})
	for i in 600:
		_world.step()
	assert_eq(_jobs(), before)


func test_someone_keeps_their_job_while_it_is_needed() -> void:
	_fill_stores({"stone": 0})
	_villager("tom").job = "stonecutter"
	_world.step()
	assert_eq(_villager("tom").job, "stonecutter")


func test_a_job_the_god_gave_stays() -> void:
	_fill_stores({"stone": 0})
	var tom := _villager("tom")
	tom.job = "woodcutter"
	tom.has_fixed_job = true
	_world.step()
	assert_eq(tom.job, "woodcutter")
	_next_morning()
	assert_eq([tom.job, tom.job_day], ["woodcutter", 1])


func test_they_gather_what_their_job_is_about() -> void:
	_fill_stores({"stone": 0})
	var tom := _villager("tom")
	tom.job = "woodcutter"
	tom.has_fixed_job = true
	for i in DAY:
		if not tom.task.is_empty():
			break
		_world.step()
	assert_eq(_world.entities[tom.task["target"]].resource["item"], "wood")


func test_when_their_goods_run_out_they_help_with_the_rest() -> void:
	for place: Place in _world.entities_of("place"):
		if place.resource.get("item", "") == "wood":
			place.resource = {}
	var tom := _villager("tom")
	tom.job = "woodcutter"
	tom.has_fixed_job = true
	for i in DAY:
		if not tom.task.is_empty():
			break
		_world.step()
	assert_ne(_world.entities[tom.task["target"]].resource["item"], "wood")


func test_with_nothing_to_gather_nobody_has_a_job() -> void:
	for place: Place in _world.entities_of("place"):
		place.resource = {}
	_world.step()
	assert_eq(_jobs(), ["", "", "", "", "", ""])


func test_jobs_survive_a_save_and_older_saves_load() -> void:
	_world.step()
	var tom := _villager("tom")
	tom.has_fixed_job = true
	var state: Dictionary = JSON.parse_string(JSON.stringify(tom.save_state()))
	var loaded: Villager = _world.spawn("villager", "loaded")
	loaded.load_state(state)
	assert_eq([loaded.job, loaded.job_day, loaded.has_fixed_job], [tom.job, 0, true])
	for key: String in ["job", "job_day", "has_fixed_job"]:
		state.erase(key)
	var older: Villager = _world.spawn("villager", "older")
	older.load_state(state)
	assert_eq([older.job, older.job_day, older.has_fixed_job], ["", -1, false])
