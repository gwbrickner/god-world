extends GutTest
## The light detail level (decision 0016) gives the same world as full detail.

const Connection := preload("res://client/connection.gd")
const Content := preload("res://content.gd")
const Main := preload("res://main.gd")
const NewWorld := preload("res://new_world.gd")
const SaveStore := preload("res://save_store.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DIR := "user://gut_light_saves"
const DAY := 1440

## Slow enough that walks take many ticks, and an odd number so rounding shows.
const SLOW := 1.7


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func _world(light: bool, walk_speed := 0.0) -> World:
	var world := NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(world), "")
	if walk_speed > 0.0:
		world.walk_speed = walk_speed
	world.set_light(light)
	return world


## Everything that has to match at both levels at any moment.
func _visible(world: World) -> Dictionary:
	var all := {}
	for villager: Villager in world.entities_of("villager"):
		var state := villager.save_state()
		for key: String in ["arrival_tick", "position_tick"]:
			state.erase(key)
		if villager.is_walking():
			state.erase("position")
			state["path"] = state["path"][-1]
		all[villager.id] = state
	return all


func _full_state(world: World) -> Dictionary:
	var all := {}
	for id in world.entities:
		all[id] = world.entities[id].save_state()
	return all


func _hopping(world: World) -> Array:
	return world.entities_of("villager").filter(
		func(villager: Villager) -> bool: return villager.arrival_tick > world.tick + 3
	)


## Steps until someone is in the middle of a long hop.
func _run_into_a_hop(world: World) -> Villager:
	for i in DAY:
		world.step()
		if not _hopping(world).is_empty():
			world.step()
			return _hopping(world)[0] if not _hopping(world).is_empty() else null
	fail_test("nobody went on a long walk")
	return null


func test_a_day_is_the_same_at_both_levels_on_every_tick() -> void:
	for walk_speed: float in [0.0, SLOW]:  # 0 = the real speed
		var full := _world(false, walk_speed)
		var light := _world(true, walk_speed)
		for i in DAY:
			full.step()
			light.step()
			if _visible(light) != _visible(full):
				assert_eq_deep(_visible(light), _visible(full))
				fail_test("they differ at tick %d" % full.tick)
				return
		light.set_light(false)
		assert_eq_deep(_full_state(light), _full_state(full))


func test_switching_back_and_forth_changes_nothing() -> void:
	var full := _world(false, SLOW)
	var switching := _world(true, SLOW)
	var mid_hop := 0
	for i in DAY:
		full.step()
		switching.step()
		if i % 7 == 0:
			mid_hop += _hopping(switching).size()
			switching.set_light(false)
			if _full_state(switching) != _full_state(full):
				assert_eq_deep(_full_state(switching), _full_state(full))
				fail_test("they differ at tick %d" % full.tick)
				return
			switching.set_light(i % 14 == 0)
	assert_gt(mid_hop, 10, "covered people in the middle of a hop")


func test_a_hopping_villager_is_not_moved_until_they_arrive() -> void:
	var world := _world(true, SLOW)
	var villager := _run_into_a_hop(world)
	if villager == null:
		return
	var start := villager.position
	var arrival := villager.arrival_tick
	var goal := villager.standing_spot()
	while world.tick < arrival - 1 and villager.arrival_tick == arrival:
		assert_eq(villager.position, start)
		world.step()
	if villager.arrival_tick != arrival:
		pass_test("interrupted on the way")
		return
	world.step()
	assert_eq(villager.position, goal)


func test_saving_in_the_middle_of_a_hop() -> void:
	var world := _world(true, SLOW)
	var villager := _run_into_a_hop(world)
	if villager == null:
		return
	var store := SaveStore.new(DIR)
	assert_true(store.write(world), store.error)
	for light: bool in [true, false]:
		var loaded := NewWorld.create(Content.load_object("config", "world"))
		loaded.walk_speed = SLOW
		assert_eq(loaded.restore(store.read(store.path_for(world.world_id))), "")
		assert_eq_deep(_full_state(loaded), _full_state(world))
		loaded.set_light(light)
		var original := NewWorld.create(Content.load_object("config", "world"))
		original.walk_speed = SLOW
		original.restore(store.read(store.path_for(world.world_id)))
		for i in 500:
			loaded.step()
			original.step()
		assert_eq_deep(_visible(loaded), _visible(original))


func test_a_villager_saved_before_light_detail_existed_still_loads() -> void:
	var world := _world(false, SLOW)
	var villager: Villager = world.entities["tom"]
	assert_true(villager.walk_to("well", world))
	var old_state := villager.save_state()
	old_state.erase("arrival_tick")
	old_state.erase("position_tick")
	var loaded := Villager.new()
	loaded.load_state(JSON.parse_string(JSON.stringify(old_state)))
	assert_true(loaded.is_walking())
	assert_eq(loaded.save_state(), villager.save_state())


func test_the_server_is_light_until_a_client_says_hello() -> void:
	var fps := Engine.max_fps
	var main: Main = add_child_autofree(Main.new())
	main._client_port = "0"
	main._start_server(DIR)
	Engine.max_fps = fps
	main.set_process(false)
	main._world.walk_speed = SLOW
	assert_true(main._world.is_light)
	var hopper := _run_into_a_hop(main._world)
	if hopper == null:
		return
	var full := NewWorld.create(Content.load_object("config", "world"))
	NewWorld.populate(full)
	full.walk_speed = SLOW
	while full.tick < main._world.tick:
		full.step()

	var client := Connection.new()
	client.open("127.0.0.1:%d" % main._client_server.port())
	var first := []
	client.received.connect(
		func(type: String, body: Dictionary, _tick: int) -> void:
			if type == "snapshot":
				first.append(body)
	)
	_pump(main, client, func() -> bool: return not first.is_empty())
	assert_false(main._world.is_light)
	assert_eq(main._world.tick, full.tick)
	for entry: Dictionary in first[0]["villagers"]:
		var where: Vector2 = full.entities[entry["id"]].position
		var seen := Vector2(entry["x"], entry["z"])
		assert_almost_eq(seen, where, Vector2(0.001, 0.001), entry["id"])
	client.close()
	_pump(main, client, func() -> bool: return main._world.is_light)


func _pump(main: Main, client: Connection, done: Callable) -> void:
	for i in 2000:
		main._process(0.0)
		client.poll(0.0)
		if done.call():
			return
		OS.delay_msec(1)
	fail_test("never happened")
