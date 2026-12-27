extends "board_test.gd"
## Two people don't talk again every minute (#770). In his village somebody sat at home by the fire
## on a winter evening. Staying in broke off every talk, and the one beside them began the next one.

var _talks: Array = []


func before_each() -> void:
	super()
	_talks.clear()
	_world.talk_started.connect(
		func(_w: World, a: Villager, b: Villager) -> void: _talks.append([_world.tick, a.id, b.id])
	)


## Mira and Tom at home on a winter evening, and Mira has to warm up.
func _winter_evening() -> void:
	_world._tick = 34 * DAY + 13 * 60
	for villager: Villager in _world.entities_of("villager"):
		villager.position = (
			Vector2(-60, -60) if villager.id not in ["mira", "tom"] else villager.position
		)
	for id: String in ["mira", "tom"]:
		var villager := _villager(id)
		villager.house = "holt_house"
		villager.position = _world.spots_at("holt_house")[0]
		villager.place = "holt_house"
		villager.set_need("hunger", 100.0)
		villager.set_need("social", 20.0)
	_villager("mira").is_warming = true
	_villager("mira").set_need("warmth", 10.0)


func test_a_talk_at_the_fire_goes_on() -> void:
	_winter_evening()
	for i in 60:
		_world.step()
	var theirs := _talks.filter(func(talk: Array) -> bool: return "mira" in talk and "tom" in talk)
	assert_eq(theirs.size(), 1, "it was a new one every minute")
	var loaded := _saved_and_loaded()
	assert_true(loaded.talks.is_too_soon(loaded.entities["tom"], loaded.entities["mira"], loaded))


func _saved_and_loaded() -> World:
	var store := SaveStore.new("user://test_not_again_%d" % Time.get_ticks_usec())
	assert_true(store.write(_world), store.error)
	var loaded := NewWorld.create(Content.load_object("config", "world"))
	assert_eq(loaded.restore(store.read(store.path_for(_world.world_id))), "")
	return loaded


func test_the_same_two_wait_some_hours_and_others_do_not() -> void:
	var tom := _villager("tom")
	var mira := _villager("mira")
	assert_false(_world.talks.is_too_soon(tom, mira, _world))
	_world.talks.start(tom, mira, _world)
	assert_true(_world.talks.is_too_soon(mira, tom, _world), "either way around")
	assert_false(_world.talks.is_too_soon(tom, _villager("ana"), _world))
	_world._tick += 6 * 60
	assert_false(_world.talks.is_too_soon(mira, tom, _world))


func test_at_most_so_many_thoughts_and_lines_a_day() -> void:
	var tom := _villager("tom")
	var mira := _villager("mira")
	var thoughts := []
	var told := []
	for i in 5:
		_world.talks.start(tom, mira, _world)
		thoughts.append(_world.talks.gets_a_thought(tom, mira, _world))
		told.append(_world.talks.is_told(tom, mira, _world))
	assert_eq(thoughts, [true, true, true, false, false])
	assert_eq(told, [true, true, false, false, false])
	_world._tick += DAY
	_world.talks.start(tom, mira, _world)
	assert_true(_world.talks.is_told(tom, mira, _world), "another day")
