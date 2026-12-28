extends GutTest
## Who gets which job in the morning (decision 0028, point 3).

const Content := preload("res://content.gd")
const Jobs := preload("res://jobs.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Orders := preload("res://orders.gd")
const Place := preload("res://place.gd")
const Speed := preload("res://speed.gd")
const Villager := preload("res://villager.gd")
const Wording := preload("res://wording.gd")
const World := preload("res://world.gd")

const DAY := 1440
const WORKERS := ["ana", "jory", "lise", "mira", "oskar", "tom"]

var _world: World
var _targets: Dictionary


func before_each() -> void:
	var config := Content.load_object("config", "world")
	config["starting_stock"] = {}
	config["self_build"]["on"] = false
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
	for id: String in WORKERS:
		_villager(id).trade = "builder"  # and there's nothing to build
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


func test_traits_decide_who_gets_a_job() -> void:
	_fill_stores({"stone": 0})
	_villager("tom").job = "stonecutter"  # yesterday
	for id: String in WORKERS:
		_villager(id).traits["driven"] = 1.0 if id == "oskar" else 0.3
	_villager("tom").traits["curious"] = 1.0
	_world.step()
	assert_eq(_villager("oskar").job, "stonecutter")


func test_when_all_suit_it_as_well_they_keep_their_job() -> void:
	for id: String in WORKERS:
		_villager(id).traits = {"brave": 0.5, "driven": 0.5, "kind": 0.5, "curious": 0.5}
	_fill_stores({"stone": 0})
	_villager("tom").job = "stonecutter"
	_world.step()
	assert_eq(_villager("tom").job, "stonecutter")


func _order(action: String, target: Variant, who: Array) -> String:
	var scope := {"all": true} if who.is_empty() else {"villagers": who}
	return Orders.new().hand_out({"scope": scope, "action": action, "target": target}, _world)


func test_the_god_gives_a_job_and_takes_it_back() -> void:
	_world.step()
	var before := _jobs()
	var tom := _villager("tom")
	watch_signals(_world)
	assert_eq(_order("work_as", "builder", ["tom"]), "")
	assert_eq([tom.job, tom.has_fixed_job], ["builder", true])
	assert_signal_emitted(_world, "order_answered")
	assert_eq(tom.order, {}, "it isn't something to carry out")
	_next_morning()
	assert_eq(tom.job, "builder")
	assert_eq(_order("any_work", null, ["tom"]), "")
	_world.step()
	assert_false(tom.has_fixed_job)
	assert_has(["gatherer", "stonecutter", "woodcutter"], tom.job, "a new one the same day")
	assert_eq(before.size(), 6)


func test_a_new_job_does_not_end_the_order_they_are_on() -> void:
	assert_eq(_order("go_to", "well", ["tom"]), "")
	assert_eq(_order("work_as", "builder", ["tom"]), "")
	assert_eq(_villager("tom").order["id"], "go_to")


func test_at_work_they_switch_right_away() -> void:
	var tom := _villager("tom")
	assert_eq(_order("work_as", "stonecutter", ["tom"]), "")
	while tom.activity != "work" and _world.tick < DAY:
		_world.step()
	assert_ne(_world.entities[tom.task["target"]].resource["item"], "wood")
	assert_eq(_order("work_as", "woodcutter", ["tom"]), "")
	_world.step()
	assert_eq(tom.activity, "work")
	assert_eq(_world.entities[tom.task["target"]].resource["item"], "wood")


func test_only_adults_get_a_job() -> void:
	assert_string_contains(_order("work_as", "builder", ["tom", "elsie"]), "only adults work")
	assert_eq(_villager("tom").job, "")
	assert_eq(_order("work_as", "builder", []), "")
	assert_eq(_jobs(), ["builder", "builder", "builder", "builder", "builder", "builder"])
	assert_eq([_villager("elsie").job, _villager("hanne").job], ["", ""])
	assert_string_contains(_order("work_as", "king", ["tom"]), "needs a job")


func test_who_gets_too_old_stops_working() -> void:
	assert_eq(_order("work_as", "builder", ["tom"]), "")
	_villager("tom").age = 60
	_world.step()
	assert_eq([_villager("tom").job, _villager("tom").has_fixed_job], ["", false])


func test_leaving_work_costs_something() -> void:
	var tom := _villager("tom")
	var order := {"id": "go_to", "target": "well", "until_tick": 0}
	assert_does_not_have(_world.pushback.costs(tom, order, "well", 10.0, _world), "leaves_work")
	while tom.activity != "work" and _world.tick < DAY:
		_world.step()
	assert_eq(_world.pushback.costs(tom, order, "well", 10.0, _world)["leaves_work"], 0.2)


func test_clients_see_the_job() -> void:
	assert_eq(_order("work_as", "builder", ["tom"]), "")
	assert_eq(Messages.villager_detail(_world, "x", "tom")["villager"]["job"], "builder")
	assert_does_not_have(Messages.villager_detail(_world, "x", "elsie")["villager"], "job")
	var speed := Speed.new({"idle": 15, "normal": 5, "fast": 0.8})
	for entry: Dictionary in Messages.snapshot(_world, speed)["villagers"]:
		if entry["id"] == "tom":
			assert_eq(entry["job"], "builder")


func test_they_remember_getting_a_job() -> void:
	var order := {"id": "work_as", "target": "builder", "until_tick": 0}
	var kind := Content.load_object("orders", "work_as")
	assert_eq(Wording.task(order, kind, _world), "work as a builder from now on")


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
	# With a tool there, they'd get it first, and with plenty of wood nobody fells a tree.
	_fill_stores({"stone": 0, "tool": 0, "wood": 40})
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


func test_with_nothing_to_gather_only_the_scholar_has_a_job() -> void:
	for place: Place in _world.entities_of("place"):
		place.resource = {}
	_world.step()
	assert_eq(_jobs(), ["", "", "", "scholar", "", ""])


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
