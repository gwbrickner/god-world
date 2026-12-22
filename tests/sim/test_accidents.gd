extends GutTest
## Work accidents (#316): who gets hurt and how often, resting, healers, and the off switch.

const Ageing := preload("res://ageing.gd")
const Content := preload("res://content.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const SaveStore := preload("res://save_store.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const DIR := "user://gut_accident_saves"

var _config: Dictionary
var _world: World
var _tom: Villager
var _hurt: Array = []


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_world = _new_world()


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func _new_world() -> World:
	var world := NewWorld.create(_config)
	assert_eq(NewWorld.populate(world), "")
	world.world_id = "accidents"
	_tom = world.entities["tom"]
	_hurt = []
	world.was_hurt.connect(func(_w: World, v: Villager) -> void: _hurt.append(v.id))
	return world


func _run_to(minute: int) -> void:
	_world.step()
	while _world.calendar.minute_of_day(_world.tick) != minute:
		_world.step()


func test_when_it_is_certain_only_adults_at_work_get_hurt_and_nobody_dies() -> void:
	_config["accidents"]["chance_per_day"] = 1.0
	_world = _new_world()
	var population: int = _world.entities_of("villager").size()
	_run_to(17 * 60)
	assert_gt(_hurt.size(), 2)
	assert_does_not_have(_hurt, "elsie", "a child")
	assert_does_not_have(_hurt, "hanne", "an elder")
	for i in 4 * DAY:
		_world.step()
	assert_eq(_world.entities_of("villager").size(), population)


func test_turned_off_there_are_none() -> void:
	_config["accidents"].merge({"on": false, "chance_per_day": 1.0}, true)
	_world = _new_world()
	_run_to(17 * 60)
	assert_eq(_hurt, [])


func test_the_chance_goes_up_with_tiredness_and_a_worn_tool() -> void:
	_tom.activity = "work"
	assert_almost_eq(_world.accidents.chance(_tom, _world), 0.002, 0.000001)
	_tom.tiredness = 1.0
	assert_almost_eq(_world.accidents.chance(_tom, _world), 0.01, 0.000001)
	_tom.tool_uses = 1.0
	assert_almost_eq(_world.accidents.chance(_tom, _world), 0.02, 0.000001)
	_tom.tool_uses = _config["economy"]["tool_uses"]
	assert_almost_eq(_world.accidents.chance(_tom, _world), 0.01, 0.000001, "a new tool")
	_tom.activity = "wander"
	assert_eq(_world.accidents.chance(_tom, _world), 0.0)


func test_one_possible_moment_a_day_during_work_hours() -> void:
	_config["accidents"]["chance_per_day"] = 1.0
	_world = _new_world()
	_run_to(8 * 60)
	for villager: Villager in _world.entities_of("villager"):
		if not _world.routine.work.is_worker(villager):
			assert_eq(villager.accident_at, 0, villager.name)
			continue
		var minute: int = villager.accident_at % DAY + _world.calendar.minute_of_day(0)
		assert_between(minute % DAY, 8 * 60 + 1, 16 * 60, villager.name)


func test_the_hurt_rest_at_home_and_mend_on_time() -> void:
	_run_to(10 * 60)
	_world.accidents.is_on = false
	_world.accidents.hurt(_tom, _world)
	var until := _tom.injured_until
	assert_eq(until, _world.tick + 4 * DAY)
	assert_true(_world.ageing.stays_home(_tom))
	assert_eq(_messages_of(_tom)["health"], "injured")
	for i in 300:
		_world.step()
	assert_eq([_tom.place, _tom.is_walking()], [_tom.house, false])
	assert_eq(_messages_of(_tom)["activity"], "hurt, in bed")
	while _world.tick < until:
		_world.step()
	assert_eq(_tom.injured_until, 0)
	assert_does_not_have(_messages_of(_tom), "health")


func test_a_healer_mends_them_twice_as_fast() -> void:
	_run_to(10 * 60)
	_world.accidents.is_on = false
	var ana: Villager = _world.entities["ana"]
	ana.trade = "healer"
	_world.accidents.hurt(_tom, _world)
	var start := _world.tick
	while _tom.injured_until > 0:
		_world.step()
	assert_between(_world.tick - start, 2 * DAY, 2 * DAY + 300)
	assert_eq(_tom.is_dying, false)
	for i in 5:
		_world.step()
	assert_eq(ana.order, {}, "the healer is free again")


func test_a_healer_leaves_the_hurt_for_the_gravely_ill() -> void:
	_run_to(10 * 60)
	_world.accidents.is_on = false
	var ana: Villager = _world.entities["ana"]
	ana.trade = "healer"
	_world.accidents.hurt(_tom, _world)
	for i in 200:
		_world.step()
	assert_eq(ana.order.get("target"), "tom")
	_world.ageing._fall_ill(_world.entities["hanne"], _world)
	for i in 300:
		_world.step()
	assert_eq(ana.order.get("target"), "hanne")


func test_the_chronicle_has_it() -> void:
	const Memories := preload("res://memories.gd")
	const BrainLink := preload("res://brain_link.gd")
	var memories := Memories.new(_world, BrainLink.new(), _config["memory_importance"])
	assert_not_null(memories)
	_world.accidents.hurt(_tom, _world)
	assert_has(_world.chronicle.lines_since(-1, 10), "Tom got hurt at work")


func test_it_is_saved_and_older_saves_start_well() -> void:
	_world.accidents.hurt(_tom, _world)
	_tom.tiredness = 0.3
	_tom.accident_at = 77
	_tom.minutes_worked = 5
	var store := SaveStore.new(DIR)
	assert_true(store.write(_world), store.error)
	var loaded := NewWorld.create(_config)
	assert_eq(loaded.restore(store.read(store.path_for(_world.world_id))), "")
	assert_eq_deep(loaded.entities["tom"].save_state(), _tom.save_state())

	# As the last build before #316 left it.
	var saved := store.read(store.path_for(_world.world_id))
	for row: Dictionary in saved["entities"]:
		for field: String in [
			"injured_until",
			"accident_at",
			"tiredness",
			"minutes_worked",
			"minutes_slept",
			"minutes_hungry"
		]:
			row["state"].erase(field)
	var old := NewWorld.create(_config)
	assert_eq(old.restore(saved), "")
	var tom: Villager = old.entities["tom"]
	assert_eq([tom.injured_until, tom.tiredness, tom.minutes_worked], [0, 0.0, 0])


func _messages_of(villager: Villager) -> Dictionary:
	return Messages._current_state(villager, _world)
