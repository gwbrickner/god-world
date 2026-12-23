extends GutTest
## The trade everyone keeps, practice, fishers and healers (decision 0043).

const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Jobs := preload("res://jobs.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const WORKERS := ["ana", "jory", "lise", "mira", "oskar", "tom"]

var _config: Dictionary
var _world: World
var _tom: Villager


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_config["self_build"]["on"] = false
	_config["births"]["max_villagers"] = 0
	_config["guilds"]["on"] = false  # they teach, see test_guilds.gd
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")
	_tom = _world.entities["tom"]


func test_the_first_villagers_each_get_a_trade_at_once() -> void:
	_world.step()
	var trades := _trades()
	for id: String in WORKERS:
		assert_true(Jobs.exists(trades[id]), id)
	assert_eq([_world.entities["elsie"].trade, _world.entities["hanne"].trade], ["", ""])
	var different := {}
	for id: String in WORKERS:
		different[trades[id]] = true
	assert_gte(different.size(), 5, "they spread out: %s" % trades)
	assert_lte(trades.values().count("healer"), 1)
	assert_eq(trades.values().count("scholar"), 1, "one for eight villagers")
	assert_eq(trades["mira"], "scholar", "the most curious")
	_run(3 * DAY)
	assert_eq(_trades(), trades, "for good")


func test_traits_and_a_parents_trade_decide() -> void:
	_give_everyone("woodcutter")
	var elsie: Villager = _world.entities["elsie"]
	elsie.age = 16.0
	for id: String in elsie.traits:
		elsie.traits[id] = 0.5
	_tom.trade = "toolmaker"
	_world.entities["mira"].trade = "toolmaker"
	var trades: Object = _world.routine.work.trades
	assert_eq(trades._likes(elsie, "toolmaker", _world), 0.8)
	assert_eq(trades._likes(elsie, "builder", _world), 0.5)
	elsie.traits["kind"] = 1.0
	assert_eq(trades._likes(elsie, "builder", _world), 1.0)
	_world.step()
	assert_true(Jobs.exists(elsie.trade), "from 16")


func test_they_work_at_their_trade_and_help_where_hands_are_missing() -> void:
	_world.routine.work._jobs._villagers_per_scholar = 100  # so that nobody has to think
	_give_everyone("woodcutter")
	_stock("food", 2000)
	_next_morning()
	assert_eq(_jobs().count("woodcutter"), 6)
	Construction.begin("workshop", Vector2(-14, -20), _world)
	_stock("wood", 40)  # something for builders to work with
	_next_morning()
	assert_eq(_jobs().count("builder"), 2, "a project with no builder")
	assert_eq(_jobs().count("woodcutter"), 4)
	assert_eq(_trades().values().count("woodcutter"), 6)
	_world.stores._change(_world.entities["food_store"].stock, "food", -2000)
	_next_morning()
	assert_between(_world.farming.days_of_food(_world), 3.0, 5.0)
	assert_eq(_jobs().count("gatherer"), 2, "food comes before building")
	assert_eq(_jobs().count("builder"), 1)
	assert_eq(_jobs().count("woodcutter"), 3, "at most half of them help out")


func test_a_trade_without_work_does_something_else() -> void:
	_give_everyone("builder")
	_next_morning()
	assert_does_not_have(_jobs(), "builder")
	assert_does_not_have(_jobs(), "")


func test_the_first_tool_comes_before_their_own_buildings_and_not_before_his() -> void:
	_give_everyone("woodcutter")
	_stock("wood", 40)
	_stock("stone", 40)
	_stock("food", 2000)
	var jobs: RefCounted = _world.routine.work._jobs
	var workshop: Place = Construction.begin("workshop", Vector2(-14, -20), _world)
	workshop.finish(Construction.kind("workshop")["place"])
	var site: Place = Construction.begin("storehouse", Vector2(14, -20), _world)
	var stock: Dictionary = _world.stores.totals(_world)
	stock.erase("tool")
	var hands := {"builder": 2}
	assert_eq(jobs._badly_needed(hands, stock, [], [], _world), ["builder", "builder", "toolmaker"])
	site.project["self_started"] = true
	assert_eq(jobs._badly_needed(hands, stock, [], [], _world), ["toolmaker", "builder", "builder"])


func test_food_comes_before_all_else_when_there_is_hardly_any() -> void:
	_stock("food", -int(_world.stores.totals(_world).get("food", 0)))
	var jobs: RefCounted = _world.routine.work._jobs
	var stock: Dictionary = _world.stores.totals(_world)
	var hands := {"builder": 1, "farmer": 1}
	var needed: Array = jobs._badly_needed(hands, stock, [], [], _world)
	assert_eq(needed[0], "farmer", "a harvest is food too")
	assert_true(jobs.brings_food(needed[1]))
	assert_eq(needed[-1], "builder")
	_stock("food", 100000)
	assert_eq(jobs._badly_needed(hands, stock, [], [], _world).slice(0, 2), ["builder", "farmer"])


func test_practice_makes_them_faster() -> void:
	var trades: Object = _world.routine.work.trades
	_tom.trade = "woodcutter"
	_tom.job = "woodcutter"
	_tom.activity = "work"
	_tom.task = {"id": "gather", "target": "forest_1", "until_tick": 0}
	assert_eq(_world.routine.work_pace(_tom, _world), 1.0)
	_tom.practice_days = 20
	assert_eq(_world.routine.work_pace(_tom, _world), 1.25)
	_tom.practice_days = 90
	assert_eq(_world.routine.work_pace(_tom, _world), 1.5)
	assert_eq(trades.practice_of(_tom), 1.0)
	_tom.job = "stonecutter"
	assert_eq(_world.routine.work_pace(_tom, _world), 1.0, "only at their own trade")
	_tom.job = "woodcutter"
	_tom.task["id"] = "build"
	assert_eq(_world.routine.work_pace(_tom, _world), 1.0)


func test_a_day_at_the_trade_counts_once() -> void:
	_give_everyone("woodcutter")
	_stock("food", 2000)
	_run(3 * DAY)
	assert_eq(_tom.practice_days, 3)
	var state: Dictionary = JSON.parse_string(JSON.stringify(_tom.save_state()))
	var copy: Villager = _world.spawn("villager", "copy")
	copy.load_state(state)
	assert_eq(copy.save_state(), _tom.save_state())
	for field: String in ["trade", "practice_days", "practice_day", "practice_minutes"]:
		state.erase(field)  # from before #303
	copy.load_state(state)
	assert_eq([copy.trade, copy.practice_days, copy.practice_day], ["", 0, -1])


func test_only_fishers_fish() -> void:
	var fishing: Place = _world.entities["fishing_spot"]
	var berries: Place = _world.entities["berry_bushes"]
	assert_eq(_gathers("fisher", fishing, berries), [true, false])
	assert_eq(_gathers("gatherer", fishing, berries), [false, true])
	for id: String in ["fishing_spot", "shell_beach"]:
		_world.entities[id].resource.erase("job")  # as in a world from before #303
	assert_eq(_gathers("fisher", fishing, berries), [true, true])
	assert_eq(NewWorld.add_new_places(_world), "")
	assert_eq(_gathers("gatherer", fishing, berries), [false, true])


func test_a_healer_goes_to_the_ill_by_themselves() -> void:
	_give_everyone("woodcutter")
	_tom.trade = "healer"
	var hanne: Villager = _world.entities["hanne"]
	_world.ageing.take_to_bed(hanne, _world)
	hanne.ill_until = _world.tick + DAY
	_run(200)
	assert_eq(_world.ageing.carer_of(hanne, _world), _tom)
	assert_eq(Messages.activity_text(_tom, _world), "looking after Hanne Fenn")
	assert_eq(_world.routine.work.trades.healer_bonus(_tom), 0.15)
	assert_eq(_world.routine.work.trades.healer_bonus(_world.entities["mira"]), 0.0)
	_run(DAY)
	assert_true(_tom.order.is_empty(), "it's over")
	assert_eq(_tom.practice_days, 2, "a night and a day")


func test_a_healer_with_another_job_from_the_god_stays_at_it() -> void:
	_give_everyone("woodcutter")
	_tom.trade = "healer"
	_world.routine.work.set_job(_tom, "builder")
	var hanne: Villager = _world.entities["hanne"]
	_world.ageing.take_to_bed(hanne, _world)
	hanne.ill_until = _world.tick + DAY
	_run(200)
	assert_null(_world.ageing.carer_of(hanne, _world))


func test_clients_see_the_trade() -> void:
	_tom.trade = "woodcutter"
	_tom.practice_days = 10
	var about: Dictionary = Messages.villager_detail(_world, "x", "tom")["villager"]
	assert_eq([about["trade"], about["practice"]], ["woodcutter", 0.25])
	assert_does_not_have(Messages.villager_detail(_world, "x", "elsie")["villager"], "trade")


func _gathers(job: String, one: Place, other: Place) -> Array:
	return [Jobs.gathers_at(job, one, _world), Jobs.gathers_at(job, other, _world)]


func _give_everyone(trade: String) -> void:
	for id: String in WORKERS:
		_world.entities[id].trade = trade


func _trades() -> Dictionary:
	var trades := {}
	for id: String in WORKERS:
		trades[id] = _world.entities[id].trade
	return trades


func _jobs() -> Array:
	return WORKERS.map(func(id: String) -> String: return _world.entities[id].job)


func _stock(item: String, count: int) -> void:
	_world.stores._change(_world.entities["food_store"].stock, item, count)


func _next_morning() -> void:
	for id: String in WORKERS:
		_world.entities[id].job_day = -1
	_world.step()


func _run(minutes: int) -> void:
	for i in minutes:
		_world.step()
