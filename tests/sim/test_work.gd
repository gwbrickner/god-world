extends GutTest
## Work hours (decision 0028): adults gather what the village needs from 08:00 to
## 16:00, with a meal at 12:00.

const Content := preload("res://content.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Orders := preload("res://orders.gd")
const Place := preload("res://place.gd")
const SaveStore := preload("res://save_store.gd")
const Villager := preload("res://villager.gd")
const Work := preload("res://work.gd")
const World := preload("res://world.gd")

const DIR := "user://gut_work_saves"

## Ticks. The world starts at 06:00.
const START := 2 * 60
const MEAL := 6 * 60
const END := 10 * 60
## The last of them to begin, 9 minutes late.
const BEGUN := START + 9
const DAY := 1440

var _world: World
var _tom: Villager


func before_each() -> void:
	_world = _new_world()
	_tom = _world.entities["tom"]


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func _new_world(changes := {}) -> World:
	var config := Content.load_object("config", "world").duplicate(true)
	config["tide"]["on"] = false  # finds stay in their hands after work
	config.merge(changes, true)
	var world := NewWorld.create(config)
	assert_eq(NewWorld.populate(world), "")
	return world


## Runs to a tick, with everyone fed and not lonely on the way.
func _run_well_to(tick: int) -> void:
	while _world.tick < tick:
		for villager: Villager in _world.entities_of("villager"):
			for need: String in villager.needs:
				villager.set_need(need, 100.0)
		_world.step()


func _workers() -> Array:
	return _world.entities_of("villager").filter(
		func(villager: Villager) -> bool: return villager.activity == "work"
	)


## Everyone at work but the scholar, who needs no goods to think.
func _gatherers() -> Array:
	return _workers().filter(func(villager: Villager) -> bool: return villager.job != "scholar")


func _ids(villagers: Array) -> Array:
	return villagers.map(func(villager: Villager) -> String: return villager.id)


func test_adults_work_from_eight_to_four() -> void:
	_run_well_to(START - 1)
	assert_eq(_workers(), [])
	_run_well_to(START + Work.late_by(_tom))
	assert_string_contains(Messages.activity_text(_tom, _world), "going to the ")
	_run_well_to(BEGUN)
	assert_eq(
		_ids(_workers()), ["ana", "jory", "lise", "mira", "oskar", "tom"], "not a child or an elder"
	)
	_run_well_to(END - 1)
	assert_eq(_workers().size(), 6)
	_run_well_to(END + 20)
	assert_eq(_workers(), [], "the last loads are in")
	for villager: Villager in _world.entities_of("villager"):
		assert_eq(villager.carrying, {})
		assert_eq(villager.task, {})


func test_they_all_go_and_eat_at_noon_and_then_work_on() -> void:
	_run_well_to(MEAL - 1)
	for villager: Villager in _workers():
		villager.set_need("hunger", 80.0)
	_world.step()
	assert_eq(_workers(), [])
	assert_eq(_tom.activity, "eat")
	for i in 40:
		_world.step()
	assert_eq(_workers().size(), 6)
	assert_gt(_tom.needs["hunger"], 80.0)


func test_they_begin_work_up_to_nine_minutes_late_by_their_id_every_day() -> void:
	var late := {}
	for villager: Villager in _world.entities_of("villager"):
		late[villager.id] = Work.late_by(villager)
	assert_eq(late.values().all(func(minutes: int) -> bool: return minutes in range(10)), true)
	assert_gt(late.values().filter(func(minutes: int) -> bool: return minutes > 0).size(), 0)
	var began := {}
	for day in 2:
		for minute in range(START - 1, START + 10):
			_run_well_to(day * DAY + minute)
			for villager: Villager in _workers():
				if villager.id not in began.get(day, {}):
					began[day] = began.get(day, {})
					began[day][villager.id] = minute - START
	for id: String in began[0]:
		assert_eq(began[0][id], late[id], "%s begins by their id" % id)
	assert_eq(began[1], began[0], "the same the next day")
	assert_eq(began[0].size(), 6)


func test_the_lowest_stock_first_and_not_everyone_for_the_same() -> void:
	_run_well_to(BEGUN)
	var targets := {}
	for villager: Villager in _gatherers():
		targets[_world.entities[villager.task["target"]].resource["item"]] = true
	assert_gt(targets.size(), 3)

	before_each()
	var stock: Dictionary = _world.entities["food_store"].stock
	for item: String in ["food", "wood", "stone", "clay"]:
		stock[item] = 1000
	for villager: Villager in _world.entities_of("villager"):
		villager.trade = "gatherer"
	_run_well_to(BEGUN)
	for villager: Villager in _gatherers():
		assert_eq(villager.task["target"], "reed_bed", "fibre is what's missing")


func test_what_the_village_has_plenty_of_is_still_gathered() -> void:
	var stock: Dictionary = _world.entities["food_store"].stock
	for item: String in ["food", "wood", "stone", "clay", "fibre"]:
		stock[item] = 1000
	_run_well_to(BEGUN)
	assert_eq(_workers().size(), 6)


func test_with_nothing_to_gather_they_have_free_time() -> void:
	for place: Place in _world.entities_of("place"):
		place.resource = {}
	_run_well_to(START + 60)
	assert_eq(_gatherers(), [])
	assert_has(["wander", "idle"], _tom.activity)


func test_an_urgent_need_comes_first_if_they_can_do_something_about_it() -> void:
	_run_well_to(START + 30)
	_tom.set_need("social", 5.0)
	_world.step()
	assert_eq(_tom.activity, "work", "nobody to talk to")
	_tom.set_need("hunger", 40.0)
	_world.step()
	assert_eq(_tom.activity, "work", "hungry, but it can wait")
	_tom.set_need("hunger", 5.0)
	_world.step()
	assert_eq([_tom.activity, _tom.task], ["eat", {}])
	for i in 80:
		_world.step()
	assert_eq(_tom.activity, "work")


func test_someone_lonely_in_a_storm_stays_in_and_has_no_work_in_hand() -> void:
	_run_well_to(START + 30)
	_world.weather._spells.assign([{"kind": "storm", "until": 9999, "cause": "nature"}])
	for villager: Villager in _world.entities_of("villager"):
		villager.set_need("social", 40.0)
		villager.activity = "idle"
		villager.task = {}
	for i in 90:
		_world.step()
		for villager: Villager in _world.entities_of("villager"):
			var is_busy: bool = villager.activity in ["work", "forage"]
			assert_eq(villager.task.is_empty(), not is_busy, villager.name)
			if villager.activity == "idle" and not villager.is_walking() and i > 40:
				assert_eq(villager.place, villager.house, villager.name)


func test_an_order_comes_first_and_then_they_work_on() -> void:
	_run_well_to(START + 30)
	var order := {"scope": {"villagers": ["tom"]}, "action": "go_to", "target": "well"}
	order["until_tick"] = float(_world.tick + 60)
	assert_eq(Orders.new().hand_out(order, _world), "")
	assert_eq([_tom.activity, _tom.task], ["go_to", {}])
	_run_well_to(START + 89)
	assert_eq(_tom.place, "well")
	_run_well_to(START + 90)
	assert_eq(_tom.activity, "work")


func test_a_talk_is_finished_before_work() -> void:
	_run_well_to(START - 5)
	var hanne: Villager = _world.entities["hanne"]
	_tom.start_talking(hanne, _world.tick + 20)
	hanne.start_talking(_tom, _world.tick + 20)
	_run_well_to(START + 14)
	assert_eq(_tom.activity, "talk")
	_run_well_to(START + 15)
	assert_eq(_tom.activity, "work")


func test_what_is_expected_is_counted_again_for_every_pick() -> void:
	var work = _world.routine.work
	var ana: Villager = _world.entities["ana"]
	var none: int = work._expected("wood", _tom, _world)
	work._next_task(_tom, _world)  # forgets what it counted
	ana.carrying["wood"] = 3
	assert_eq(work._expected("wood", _tom, _world), none + 3, "what the others hold")
	work._next_task(_tom, _world)
	ana.carrying["wood"] = 5
	assert_eq(work._expected("wood", _tom, _world), none + 5, "not what it was last time")
	work._next_task(ana, _world)
	assert_eq(work._expected("wood", ana, _world), none, "never their own")


func test_the_same_on_every_tick_at_both_detail_levels_and_after_a_save() -> void:
	var slow := {"walk_speed": 3.3}
	var full := _new_world(slow)
	var light := _new_world(slow)
	light.world_id = full.world_id  # chance goes by it
	light.set_light(true)
	var at_first: Dictionary = full.stores.made.duplicate()
	var store := SaveStore.new(DIR)
	for i in 3 * DAY:
		full.step()
		light.step()
		if i % 500 == 0:
			assert_true(store.write(light), store.error)
			var config := Content.load_object("config", "world")
			config.merge(slow, true)
			var loaded := NewWorld.create(config)
			assert_eq(loaded.restore(store.read(store.path_for(light.world_id))), "")
			loaded.set_light(true)
			light = loaded
		for id in full.entities:
			var one: RefCounted = full.entities[id]
			var other: RefCounted = light.entities[id]
			var is_same: bool = (
				(
					[one.activity, one.task, one.carrying, one.place, one.needs]
					== [other.activity, other.task, other.carrying, other.place, other.needs]
				)
				if one is Villager
				else _is_same(one, other)
			)
			if not is_same:
				fail_test("%s differs at tick %d" % [id, full.tick])
				return
	# What's in the stores at one moment is chance: wood gets built away the day it comes.
	for item: String in ["food", "wood", "stone", "clay", "fibre"]:
		assert_gt(full.stores.made.get(item, 0), at_first.get(item, 0), "they worked for %s" % item)
	assert_eq(full.stores.made, light.stores.made)


static func _is_same(one: RefCounted, other: RefCounted) -> bool:
	if one.kind == "animal":
		return one.save_state() == other.save_state()
	return [one.stock, one.left] == [other.stock, other.left]
