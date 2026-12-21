extends GutTest
## Needs and the daily routine. The rules here are fixed test values, so tuning
## content/ can't break them. The full-day tests at the end use the real content.

const Content := preload("res://content.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const Routine := preload("res://routine.gd")
const SaveStore := preload("res://save_store.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DIR := "user://gut_routine_saves"
const NOON := 12 * 60
const NIGHT := 23 * 60


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func _need(id: String, satisfied_by: String, decay: float, refill: float) -> Dictionary:
	return {
		"id": id,
		"active": satisfied_by != "none",
		"start": 80,
		"decay_per_hour": decay,
		"decays_while_asleep": id == "hunger",
		"satisfied_by": satisfied_by,
		"refill_per_hour": refill,
	}


## Two houses 40 m apart with a food store between them. Sleep is 22:00 to 06:00.
func _world(start_minute: int) -> World:
	var config := Content.load_object("config", "world")
	config["start_minute_of_day"] = start_minute
	config["walk_speed"] = 60
	config["talk_radius"] = 3
	config["talk_minutes"] = 20
	var world := World.new(config)
	var needs: Array[Dictionary] = [
		_need("hunger", "eat", 6.0, 120.0),
		_need("rest", "sleep", 6.0, 12.0),
		_need("social", "talk", 3.0, 60.0),
		_need("safety", "none", 6.0, 6.0),
	]
	world.routine = Routine.new(needs, {"sleep_from": 1320, "sleep_to": 360}, config)
	_add_place(world, "home_a", -20.0, ["sleep"])
	_add_place(world, "home_b", 20.0, ["sleep"])
	_add_place(world, "store", 0.0, ["eat"])
	return world


func _add_place(world: World, id: String, x: float, provides: Array) -> void:
	var data := {"label": id, "x": x, "z": 0, "radius": 3, "provides": provides}
	world.spawn("place", id).setup(data)


func _add_villager(world: World, id: String, house: String, needs := {}) -> Villager:
	var all_needs := {"hunger": 80, "rest": 80, "social": 80, "safety": 80}
	all_needs.merge(needs, true)
	var data := {"name": id, "family": "test", "house": house, "age": 30, "traits": {}}
	var villager: Villager = world.spawn("villager", id)
	villager.setup(data, all_needs)
	villager.position = world.free_spot_at(house, Vector2.ZERO, villager)
	villager.place = house
	return villager


func _run(world: World, ticks: int) -> void:
	for i in ticks:
		world.step()


func _states(world: World) -> Dictionary:
	var states := {}
	for id in world.entities:
		states[id] = world.entities[id].save_state()
	return states


func test_needs_go_down_by_their_hourly_rate() -> void:
	var world := _world(NOON)
	var villager := _add_villager(world, "a", "home_a")
	_run(world, 60)
	assert_almost_eq(villager.needs["hunger"], 74.0, 0.001)
	assert_almost_eq(villager.needs["rest"], 74.0, 0.001)
	assert_almost_eq(villager.needs["social"], 77.0, 0.001)
	assert_eq(villager.needs["safety"], 80.0, "inactive needs never change")
	assert_eq(villager.activity, "idle")


func test_needs_stay_between_0_and_100() -> void:
	var villager := Villager.new()
	villager.set_need("hunger", -0.5)
	assert_eq(villager.needs["hunger"], 0.0)
	villager.set_need("hunger", 100.5)
	assert_eq(villager.needs["hunger"], 100.0)


func test_hungry_villager_walks_to_the_store_and_eats_until_full() -> void:
	var world := _world(NOON)
	var villager := _add_villager(world, "a", "home_a", {"hunger": 49})
	world.step()
	assert_eq(villager.activity, "eat")
	assert_eq(villager.doing(), "", "still on the way")
	world.step()
	assert_eq(villager.doing(), "eat")
	assert_eq(villager.place, "store")
	var before: float = villager.needs["hunger"]
	_run(world, 10)
	assert_almost_eq(villager.needs["hunger"], before + 20.0, 0.01, "2 per minute, no decay")
	_run(world, 20)
	assert_eq(villager.activity, "idle")
	assert_gt(villager.needs["hunger"], 98.0)


func test_not_hungry_enough_stays_put() -> void:
	var world := _world(NOON)
	var villager := _add_villager(world, "a", "home_a", {"hunger": 51})
	world.step()
	assert_eq(villager.activity, "idle")
	assert_eq(villager.place, "home_a")


func test_bedtime_beats_hunger_and_a_talk() -> void:
	var world := _world(NIGHT - 65)  # 5 minutes before bedtime
	var a := _add_villager(world, "a", "home_a", {"social": 20})
	var b := _add_villager(world, "b", "home_a", {"social": 20, "hunger": 30})
	b.activity = "idle"
	a.start_talking(b, 1000)
	b.start_talking(a, 1000)
	world.step()
	assert_eq(a.doing(), "talk")
	_run(world, 4)
	for villager: Villager in [a, b]:
		assert_eq(villager.activity, "sleep")
		assert_eq(villager.talk_partner, "")


func test_sleep_refills_rest_and_only_hunger_goes_down() -> void:
	var world := _world(NIGHT)
	var villager := _add_villager(world, "a", "home_a", {"rest": 40})
	world.step()
	assert_eq(villager.doing(), "sleep")
	var before := villager.needs.duplicate()
	_run(world, 60)
	assert_almost_eq(villager.needs["rest"], before["rest"] + 12.0, 0.001)
	assert_almost_eq(villager.needs["hunger"], before["hunger"] - 6.0, 0.001)
	assert_eq(villager.needs["social"], before["social"])


func test_sleep_hours_wrap_past_midnight() -> void:
	var routine := _world(NOON).routine
	assert_false(routine.is_bedtime(1319))
	assert_true(routine.is_bedtime(1320))
	assert_true(routine.is_bedtime(0))
	assert_true(routine.is_bedtime(359))
	assert_false(routine.is_bedtime(360))


func test_two_lonely_villagers_nearby_talk() -> void:
	var world := _world(NOON)
	var a := _add_villager(world, "a", "home_a", {"social": 40})
	var b := _add_villager(world, "b", "home_a", {"social": 45})
	world.step()
	assert_eq([a.activity, a.talk_partner], ["talk", "b"])
	assert_eq([b.activity, b.talk_partner], ["talk", "a"])
	_run(world, 20)
	assert_eq([a.activity, b.activity], ["idle", "idle"])
	assert_eq([a.talk_partner, a.talk_until], ["", 0])
	assert_almost_eq(a.needs["social"], 39.95 + 20.0, 0.001)
	assert_almost_eq(b.needs["social"], 44.95 + 20.0, 0.001)


func test_no_talk_with_someone_busy_or_content() -> void:
	var world := _world(NOON)
	var lonely := _add_villager(world, "a", "home_a", {"social": 40})
	_add_villager(world, "content", "home_a", {"social": 90})
	_add_villager(world, "hungry", "home_a", {"social": 40, "hunger": 10})
	_run(world, 2)
	assert_eq(lonely.activity, "idle")
	assert_eq(lonely.place, "home_a", "nobody to walk to either")


func test_a_lonely_villager_walks_over_to_another_one() -> void:
	var world := _world(NOON)
	world.walk_speed = 5.0
	var a := _add_villager(world, "a", "home_a", {"social": 40})
	var b := _add_villager(world, "b", "home_b", {"social": 45})
	var b_position := b.position
	world.step()
	assert_eq(a.destination, "home_b")
	assert_eq(b.position, b_position, "the one being visited waits")
	_run(world, 15)
	assert_eq([a.activity, a.talk_partner, a.place], ["talk", "b", "home_b"])
	assert_eq([b.activity, b.talk_partner, b.position], ["talk", "a", b_position])
	assert_lt(a.position.distance_to(b.position), 3.0)


func test_company_across_a_crowded_place_is_reached() -> void:
	var world := _world(NOON)
	var spots := world.spots_at("store")
	var a := _add_villager(world, "a", "home_a", {"social": 40})
	var b := _add_villager(world, "b", "home_a", {"social": 40})
	a.position = spots[0]
	b.position = spots[8]
	for i in spots.size():
		if i != 0 and i != 8:
			_add_villager(world, "crowd_%d" % i, "home_a").position = spots[i]
	for id in world.entities:
		if world.entities[id] is Villager:
			world.entities[id].place = "store"
	_run(world, 3)
	assert_eq([a.talk_partner, b.talk_partner], ["b", "a"])


func test_a_third_villager_does_not_join_a_talk() -> void:
	var world := _world(NOON)
	for id: String in ["a", "b", "c"]:
		_add_villager(world, id, "home_a", {"social": 40})
	world.step()
	var talking := world.entities_of("villager").filter(
		func(v: Villager) -> bool: return v.activity == "talk"
	)
	assert_eq(talking.size(), 2)
	for villager: Villager in talking:
		assert_eq(world.entities[villager.talk_partner].talk_partner, villager.id)


func test_saving_mid_decay_keeps_needs_exact() -> void:
	var world := NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(world), "")
	var store := SaveStore.new(DIR)
	var seen := {}
	# Save at uneven moments, so eating, talking and sleeping are all covered.
	for i in 20:
		_run(world, 97 if i % 2 == 0 else 53)
		assert_true(store.write(world), store.error)
		var loaded := NewWorld.create(Content.load_object("config", "world"))
		assert_eq(loaded.restore(store.read(store.path_for(world.world_id))), "")
		if _states(loaded) != _states(world):
			assert_eq_deep(_states(loaded), _states(world))
			return
		for villager: Villager in world.entities_of("villager"):
			seen[villager.activity] = true
		if i % 3 == 0:
			world = loaded  # and carry on from the loaded one
	assert_true(seen.has("sleep"), "covered a night")


func test_a_loaded_world_makes_the_same_choices() -> void:
	var world := NewWorld.create(Content.load_object("config", "world"))
	NewWorld.populate(world)
	while not world.entities_of("villager").any(
		func(v: Villager) -> bool: return v.activity == "talk"
	):
		if world.tick > 2000:
			fail_test("nobody ever talked")
			return
		world.step()
	var store := SaveStore.new(DIR)
	store.write(world)
	var loaded := NewWorld.create(Content.load_object("config", "world"))
	loaded.restore(store.read(store.path_for(world.world_id)))
	_run(world, 1440)
	_run(loaded, 1440)
	assert_eq_deep(_states(loaded), _states(world))


func test_a_villager_saved_before_routines_existed_still_loads() -> void:
	var world := _world(NOON)
	var villager := _add_villager(world, "a", "home_a", {"hunger": 20})
	var old_state := villager.save_state()
	for key: String in ["activity", "talk_partner", "talk_until"]:
		old_state.erase(key)
	var loaded: Villager = world.spawn("villager", "old")
	loaded.load_state(JSON.parse_string(JSON.stringify(old_state)))
	assert_eq(loaded.save_state(), villager.save_state())
	world.step()
	assert_eq(loaded.activity, "eat")


func test_three_days_with_the_real_content() -> void:
	var world := NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(world), "")
	var villagers := world.entities_of("villager")
	var ate := {}
	var talked := {}
	var at_zero := {}
	for i in 3 * 1440:
		world.step()
		var minute := world.calendar.minute_of_day(world.tick)
		for villager: Villager in villagers:
			var where := "%s at %s" % [villager.id, world.time_text()]
			if villager.doing() == "eat":
				ate["%s %d" % [villager.id, world.calendar.day(world.tick)]] = true
			if villager.doing() == "talk":
				talked[villager.id] = true
			if minute == 3 * 60:
				assert_eq([villager.doing(), villager.place], ["sleep", villager.house], where)
			for need: String in villager.needs:
				var key := "%s %s" % [villager.id, need]
				at_zero[key] = at_zero.get(key, 0) + 1 if villager.needs[need] == 0.0 else 0
				if at_zero[key] > 60:
					fail_test("%s: %s at 0 for over an hour" % [where, need])
					return
	assert_eq(ate.size(), 3 * villagers.size(), "everyone eats every day")
	assert_eq(talked.size(), villagers.size(), "everyone talks")
