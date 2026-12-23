extends GutTest
## Free time (decision 0021): villagers with nothing to do stroll between places
## near home. Fixed test values, so tuning content/ can't break these.

const Content := preload("res://content.gd")
const Place := preload("res://place.gd")
const Routine := preload("res://routine.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const NOON := 12 * 60
const LINGER := 30


func _need(id: String, satisfied_by: String) -> Dictionary:
	return {
		"id": id,
		"active": true,
		"start": 100,
		"decay_per_hour": 1.0,
		"decays_while_asleep": false,
		"satisfied_by": satisfied_by,
		"refill_per_hour": 60.0,
		"act_below": 50,
	}


## Home, the well and the store are within 30 m of home. The hill is 40 m away.
func _world(start_minute := NOON) -> World:
	var config := Content.load_object("config", "world")
	config["start_minute_of_day"] = start_minute
	config["light"]["on"] = false  # early nights are in test_light.gd
	config["walk_speed"] = 60
	config["talk_radius"] = 3
	config["talk_minutes"] = 20
	config["wander_radius"] = 30
	config["wander_linger_minutes"] = LINGER
	var world := World.new(config)
	var needs: Array[Dictionary] = [_need("hunger", "eat"), _need("social", "talk")]
	world.routine = Routine.new(needs, {"sleep_from": 1320, "sleep_to": 360}, config)
	_add_place(world, "home", -20.0, 0.0, ["sleep"])
	_add_place(world, "store", 0.0, 0.0, ["eat"])
	_add_place(world, "well", -20.0, 20.0, [])
	_add_place(world, "hill", 20.0, 0.0, [])
	return world


func _add_place(world: World, id: String, x: float, z: float, provides: Array) -> void:
	var data := {"label": id, "x": x, "z": z, "radius": 3, "provides": provides}
	data["stores"] = "eat" in provides
	var place := world.spawn("place", id) as Place
	place.setup(data)
	if place.is_store:
		place.stock["food"] = 1000


func _add_villager(world: World, id: String, needs := {}) -> Villager:
	var all_needs := {"hunger": 100, "social": 100}
	all_needs.merge(needs, true)
	var data := {"name": id, "family": "test", "house": "home", "age": 30, "traits": {}}
	var villager: Villager = world.spawn("villager", id)
	villager.setup(data, all_needs)
	villager.position = world.free_spot_at("home", Vector2.ZERO, villager)
	villager.place = "home"
	return villager


func _run(world: World, ticks: int) -> void:
	for i in ticks:
		world.step()


func test_strolls_somewhere_near_home_lingers_and_moves_on() -> void:
	var world := _world()
	var villager := _add_villager(world, "a")
	var visited := {}
	var last_place := "home"
	world.step()
	for visit in 12:
		assert_eq(villager.activity, "wander")
		assert_true(villager.is_walking())
		assert_ne(villager.destination, last_place, "never where they already are")
		while villager.is_walking():
			world.step()
		last_place = villager.place
		visited[last_place] = true
		var spot := villager.position
		_run(world, LINGER - 1)
		assert_eq(villager.position, spot, "lingers")
		world.step()
	var places := visited.keys()
	places.sort()
	assert_eq(places, ["home", "store", "well"], "the hill is too far from home")


func test_a_need_interrupts_lingering_and_strolling() -> void:
	for walk_speed: float in [60.0, 1.0]:
		var world := _world()
		world.walk_speed = walk_speed
		var villager := _add_villager(world, "a")
		_run(world, 5)
		assert_eq(villager.is_walking(), walk_speed == 1.0)
		assert_eq(villager.activity, "wander")
		villager.set_need("hunger", 40.0)
		world.step()
		assert_eq(villager.activity, "eat", "walking %s m per tick" % walk_speed)
		assert_true(villager.destination == "store" or villager.place == "store")


func test_bedtime_interrupts_and_nobody_wanders_at_night() -> void:
	var world := _world(22 * 60 - 5)
	var villager := _add_villager(world, "a")
	_run(world, 4)
	assert_eq(villager.activity, "wander")
	for i in 8 * 60:
		world.step()
		if villager.activity != "sleep":
			fail_test("%s at %s" % [villager.activity, world.time_text()])
			return
	_run(world, 1)
	assert_eq(villager.activity, "wander", "up at 06:00")


func test_wanderers_who_get_lonely_find_each_other() -> void:
	var world := _world()
	var a := _add_villager(world, "a")
	var b := _add_villager(world, "b")
	_run(world, 5)
	a.set_need("social", 40.0)
	b.set_need("social", 40.0)
	_run(world, 5)
	assert_eq([a.talk_partner, b.talk_partner], ["b", "a"])


func test_a_lonely_villager_with_no_company_wanders() -> void:
	var world := _world()
	var villager := _add_villager(world, "a", {"social": 40})
	var content := _add_villager(world, "b")
	var visited := {}
	for i in 4 * LINGER:
		world.step()
		assert_eq(villager.activity, "wander")
		visited[villager.place] = true
	assert_gt(visited.size(), 2)
	content.set_need("social", 40.0)
	_run(world, 5)
	assert_eq(villager.talk_partner, "b", "until someone else wants to talk")


func test_someone_on_their_way_is_waited_for() -> void:
	var world := _world()
	world.walk_speed = 1.0
	var a := _add_villager(world, "a")
	var b := _add_villager(world, "b")
	b.place = "store"
	b.position = world.free_spot_at("store", Vector2.ZERO, b)
	a.set_need("social", 40.0)
	b.set_need("social", 40.0)
	world.step()
	assert_true(a.is_walking())
	var spot := b.position
	while a.is_walking():
		assert_eq([b.activity, b.position], ["idle", spot])
		world.step()
	assert_eq([a.talk_partner, b.talk_partner], ["b", "a"])


func test_picks_are_the_same_after_a_save_and_load() -> void:
	var world := _world()
	world.ground.make(world)  # as in any real world, so that they tread trails in both
	for id: String in ["a", "b", "c"]:
		_add_villager(world, id)
	_run(world, 47)
	var loaded := _world()
	var entities := []
	for id in world.entities:
		var state: Dictionary = world.entities[id].save_state()
		entities.append({"id": id, "kind": world.entities[id].kind, "state": state})
	var saved := {"tick": world.tick, "world_id": world.world_id, "entities": entities}
	saved["ground"] = world.ground.save_state()  # they walk where it's trodden
	saved = JSON.parse_string(JSON.stringify(saved, "", true, true))
	assert_eq(loaded.restore(saved), "")
	for i in 400:
		world.step()
		loaded.step()
		for id in world.entities:
			if world.entities[id].save_state() != loaded.entities[id].save_state():
				assert_eq_deep(loaded.entities[id].save_state(), world.entities[id].save_state())
				return
	assert_eq(loaded.tick, world.tick)


func test_villagers_do_not_all_pick_the_same_place() -> void:
	var routine := _world().routine
	var picks := {}
	for id: String in ["ana", "tom", "mira", "jory", "lise", "hanne"]:
		picks[routine._pick(id, 100, 3)] = true
	assert_gt(picks.size(), 1)
