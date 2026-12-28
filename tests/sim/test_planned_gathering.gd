extends GutTest
## Gathering in their free time, as part of a morning plan (decision 0032).

const Content := preload("res://content.gd")
const Goals := preload("res://goals.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Villager := preload("res://villager.gd")
const Work := preload("res://work.gd")
const World := preload("res://world.gd")

const DAY := 1440
const BERRIES := {"action": "gather", "target": "shoals"}
const WELL := {"action": "go_to", "target": "well"}

var _world: World
var _hanne: Villager  # an elder, so she has all day


func before_each() -> void:
	_world = _new_world()
	_hanne = _world.entities["hanne"]


func _new_world(walk_speed := 15.0) -> World:
	var config := Content.load_object("config", "world")
	config["walk_speed"] = walk_speed
	var world := NewWorld.create(config)
	assert_eq(NewWorld.populate(world), "")
	return world


## Needs that never call, so only free time and work are left.
func _step(world: World) -> void:
	for villager: Villager in world.entities_of("villager"):
		for need: String in villager.needs:
			villager.set_need(need, 100.0)
	world.step()


func _plan(world: World, id: String, choices: Array) -> void:
	world.step()
	var villager: Villager = world.entities[id]
	villager.goals = Goals.from_choices(choices, villager, world)
	assert_eq(villager.goals.size(), choices.size())
	villager.activity = "idle"


func _step_until(done: Callable) -> void:
	for i in DAY:
		if done.call():
			return
		_step(_world)
	fail_test("never happened")


func _fish_it_all() -> void:
	var wilds: RefCounted = _world.wilds
	for number: int in wilds.things.keys():
		if wilds.kind_of(number)["id"] == "fish":
			wilds.take(number, 100)
	wilds.harvest.recount(_world)


func test_the_menu_offers_places_with_something_left() -> void:
	_fish_it_all()
	var targets := []
	for entry: Dictionary in Goals.menu(_hanne, _world):
		if entry["id"] == "gather":
			targets = entry["targets"].map(func(t: Dictionary) -> String: return t["id"])
	assert_has(targets, "quarry_1")
	assert_has(targets, "forest_1")
	assert_does_not_have(targets, "berry_bushes", "bare in spring")
	assert_does_not_have(targets, "shoals")
	assert_does_not_have(targets, "well")


func test_they_bring_one_load_to_the_store_and_go_on() -> void:
	_plan(_world, "hanne", [BERRIES, WELL])
	var before: int = _world.stores.made["food"]
	var reached := []
	_world.goal_reached.connect(
		func(_w: World, villager: Villager, goal: Dictionary) -> void:
			reached.append([villager.id, goal["id"], villager.place])
	)
	var seen := {}
	while _hanne.goals.size() == 2 and _world.tick < 700:
		_step(_world)
		seen[Messages.activity_text(_hanne, _world)] = true
	assert_has(seen, "going fishing")
	assert_has(seen, "fishing")
	assert_true(seen.keys().any(func(t: String) -> bool: return t.begins_with("carrying ")))
	assert_eq(reached[0], ["hanne", "gather", "food_store"])
	assert_eq(_hanne.goals[0]["id"], "go_to")
	assert_eq(_hanne.carrying, {})
	assert_gt(_world.stores.made["food"], before)


func test_someone_hungry_eats_what_they_gathered() -> void:
	_plan(_world, "hanne", [BERRIES])
	_step_until(func() -> bool: return "food" in _hanne.carrying)
	_hanne.set_need("hunger", 30.0)
	_world.step()
	assert_eq([_hanne.activity, _hanne.place], ["eat", "shoals"])


func test_a_place_that_ran_out_ends_the_goal_without_a_memory() -> void:
	_plan(_world, "hanne", [BERRIES, WELL])
	_fish_it_all()
	assert_true(Goals.is_valid(_hanne.goals[0], _hanne, _world), "it was fine when they chose it")
	watch_signals(_world)
	_step_until(func() -> bool: return _hanne.goals.size() == 1)
	assert_signal_not_emitted(_world, "goal_reached")


func test_work_comes_first() -> void:
	_plan(_world, "tom", [{"action": "gather", "target": "reed_bed"}])
	var tom: Villager = _world.entities["tom"]
	_step_until(func() -> bool: return _world.calendar.minute_of_day(_world.tick) == 8 * 60)
	# Until his own first minute he only ends the walk that he's on, and starts nothing new.
	var was_going := tom.destination
	var begins := 8 * 60 + Work.late_by(tom)
	while _world.calendar.minute_of_day(_world.tick) < begins:
		assert_has([was_going, ""], tom.destination)
		var gathers := tom.goals.any(func(goal: Dictionary) -> bool: return "work_until" in goal)
		assert_false(gathers, "he doesn't begin to gather either")
		_step(_world)
	assert_eq(tom.activity, "work")


func test_time_spent_on_something_else_is_not_gathering() -> void:
	_plan(_world, "hanne", [BERRIES])
	_step_until(func() -> bool: return "work_until" in _hanne.goals[0])
	_hanne.goals[0]["last_tick"] = _world.tick - 100
	_hanne.goals[0]["work_until"] = _world.tick - 50
	_step(_world)
	assert_eq(_hanne.carrying, {})
	assert_gt(_hanne.goals[0]["work_until"], _world.tick)


func test_it_is_the_same_after_a_restart_and_at_both_detail_levels() -> void:
	var light := _new_world(3.3)
	var full := _new_world(3.3)
	light.world_id = full.world_id  # chance goes by it
	light.set_light(true)
	var spots := ["shoals", "forest_1", "reed_bed", "shoals"]
	for world: World in [full, light]:
		var villagers := world.entities_of("villager")
		for i in villagers.size():
			_plan(world, villagers[i].id, [{"action": "gather", "target": spots[i % 4]}, WELL])
	var loads := [0]
	full.goal_reached.connect(
		func(_w: World, _v: Villager, goal: Dictionary) -> void:
			loads[0] += int(goal["id"] == "gather")
	)
	for i in 2 * DAY:
		full.step()
		light.step()
		for villager: Villager in full.entities_of("villager"):
			var other: Villager = light.entities[villager.id]
			if i % 50 == 0:
				var state: Dictionary = JSON.parse_string(
					JSON.stringify(other.save_state(), "", true, true)
				)
				other.load_state(state)
			var one := [villager.activity, villager.goals, villager.needs, villager.carrying]
			if one != [other.activity, other.goals, other.needs, other.carrying]:
				fail_test("%s differs at tick %d" % [villager.id, full.tick])
				return
	assert_gt(loads[0], 2)
