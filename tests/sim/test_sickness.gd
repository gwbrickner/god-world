extends GutTest
## Ordinary sickness (#317): catching it, resting, healers, who dies, and that it dies out.

const Ageing := preload("res://ageing.gd")
const Content := preload("res://content.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const SaveStore := preload("res://save_store.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const DIR := "user://gut_sickness_saves"

var _config: Dictionary
var _world: World
var _tom: Villager
var _mira: Villager


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_config["accidents"]["on"] = false
	_make_world()


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


## With these numbers in `sickness`.
func _make_world(changes := {}, world_id := "sickness") -> void:
	_config["sickness"].merge(changes, true)
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")
	_world.world_id = world_id
	_tom = _world.entities["tom"]
	_mira = _world.entities["mira"]


func _run(ticks: int) -> void:
	for i in ticks:
		_world.step()


func test_the_sick_rest_at_home_and_get_better() -> void:
	_make_world({"on": false})
	_run(300)
	_world.sickness.fall_sick(_tom, _world)
	var until := _tom.sick_until
	assert_eq(until, _world.tick + 3 * DAY)
	assert_eq(Messages._current_state(_tom, _world)["health"], "sick")
	_run(300)
	assert_eq([_tom.place, _tom.is_walking()], [_tom.house, false])
	_run(until - _world.tick)
	assert_eq([_tom.sick_until, _tom.immune_until], [0, until + 10 * DAY])
	assert_does_not_have(Messages._current_state(_tom, _world), "health")


func test_a_healer_shortens_it() -> void:
	_make_world({"on": false})
	_run(300)
	_world.entities["ana"].trade = "healer"
	_world.sickness.fall_sick(_tom, _world)
	var start := _world.tick
	while _tom.sick_until > 0:
		_world.step()
	assert_between(_world.tick - start, 3 * DAY / 2, 3 * DAY / 2 + 300)


func test_the_chance_by_house_talk_winter_and_diet() -> void:
	_make_world(
		{
			"start_chance_per_day": 0.002,
			"winter_factor": 2,
			"poor_diet_factor": 2,
			"varied_diet_factor": 0.75,
			"house_chance": 0.05,
			"talk_chance": 0.02
		}
	)
	var sick := [_mira]
	var chance := func(who: Array) -> float: return _world.sickness.chance(_tom, who, _world)
	assert_almost_eq(chance.call([]), 0.002, 0.000001)
	assert_almost_eq(chance.call(sick), 1.0 - 0.998 * 0.95, 0.000001, "they share a house")
	sick = [_world.entities["ana"]]
	assert_almost_eq(chance.call(sick), 0.002, 0.000001)
	_tom.met.append("ana")
	assert_almost_eq(chance.call(sick), 1.0 - 0.998 * 0.98, 0.000001, "they talked")
	_tom.diet = [[0, "fish", 20]]
	assert_almost_eq(chance.call([]), 0.004, 0.000001)
	_tom.diet = [[0, "fish", 5], [0, "nuts", 5], [0, "berries", 5]]
	assert_almost_eq(chance.call([]), 0.0015, 0.000001)
	_tom.diet = []
	_world._tick = 31 * DAY
	assert_almost_eq(chance.call([]), 0.004, 0.000001, "winter")


func test_talks_are_remembered_until_the_morning() -> void:
	_make_world({"on": false})
	_run(1)
	while _world.calendar.minute_of_day(_world.tick) != 1200:
		_world.step()
	var talked: Array = _world.entities_of("villager").filter(
		func(v: Villager) -> bool: return not v.met.is_empty()
	)
	assert_gt(talked.size(), 1)
	while _world.calendar.minute_of_day(_world.tick) != 360:
		_world.step()
	for villager: Villager in _world.entities_of("villager"):
		assert_eq(villager.met, [], villager.name)


func test_whoever_had_it_is_safe_for_a_season_and_off_means_off() -> void:
	_make_world({"start_chance_per_day": 1.0})
	_tom.immune_until = 5 * DAY
	_run(2 * DAY)
	assert_eq(_tom.sick_until, 0)
	assert_gt(_mira.sick_until, 0)
	_make_world({"on": false})
	_run(2 * DAY)
	assert_eq(_world.sickness._sick(_world), [])


func test_it_kills_only_the_starving_and_the_gravely_ill() -> void:
	_make_world({"start_chance_per_day": 1.0, "weak_death_chance": 1.0})
	_world._tick = 300
	for villager: Villager in _world.entities_of("villager"):
		_world.sickness.fall_sick(villager, _world)
	_tom.is_starving = true
	var hanne: Villager = _world.entities["hanne"]
	hanne.ill_until = _world.tick + DAY
	_world.sickness._go_round(_world)
	var dead: Array = _world.deaths.dead.map(func(one: Dictionary) -> String: return one["id"])
	dead.sort()
	assert_eq(dead, ["hanne", "tom"])
	assert_eq(_world.deaths.dead[0]["cause"], "sickness")


func test_one_line_when_it_goes_around_and_one_when_it_is_over() -> void:
	_make_world({"on": false})
	_world.sickness.fall_sick(_tom, _world)
	assert_does_not_have(_lines(), "A sickness is going around the village", "one cold")
	_world.sickness.fall_sick(_mira, _world)
	_world.sickness.fall_sick(_world.entities["ana"], _world)
	_run(4 * DAY)
	assert_eq(_lines().count("A sickness is going around the village"), 1)
	assert_eq(_lines().count("The sickness is over"), 1)


func test_it_always_dies_out() -> void:
	# Ten times as catching as the config says, in 60 villages. Days instead of ticks.
	for i in 60:
		_make_world(
			{"start_chance_per_day": 0.0, "house_chance": 0.5, "talk_chance": 0.2}, "village %d" % i
		)
		_world.sickness.fall_sick(_tom, _world)
		var days := 0
		while not _world.sickness._sick(_world).is_empty() and days < 100:
			days += 1
			_world._tick += DAY
			for villager: Villager in _world.sickness._sick(_world):
				_world.sickness._mend(villager, _world)
			for villager: Villager in _world.entities_of("villager"):
				villager.met = [_world.entities_of("villager")[(days + i) % 8].id]
			_world.sickness._go_round(_world)
		assert_lt(days, 60, "village %d" % i)


func test_it_is_saved_and_older_saves_start_well() -> void:
	_world.sickness.fall_sick(_tom, _world)
	_world.sickness.fall_sick(_mira, _world)
	_tom.immune_until = 99
	_tom.met.append("ana")
	_tom.diet = [[0, "fish", 3]]
	_world.stores.make(_tom, "food", 2, "fish")
	var store := SaveStore.new(DIR)
	assert_true(store.write(_world), store.error)
	var loaded := NewWorld.create(_config)
	assert_eq(loaded.restore(store.read(store.path_for(_world.world_id))), "")
	assert_eq_deep(loaded.entities["tom"].save_state(), _tom.save_state())
	assert_true(loaded.sickness.is_outbreak)

	# As the last build before #317 left it.
	var saved := store.read(store.path_for(_world.world_id))
	saved.erase("is_outbreak")
	for row: Dictionary in saved["entities"]:
		for field: String in ["sick_until", "immune_until", "met", "diet", "food_from"]:
			row["state"].erase(field)
		if row["kind"] == "place":
			row["state"]["resource"].erase("food_source")
	var old := NewWorld.create(_config)
	assert_eq(old.restore(saved), "")
	assert_eq(NewWorld.add_new_places(old), "")
	assert_eq([old.entities["tom"].sick_until, old.entities["tom"].diet], [0, []])
	assert_eq(old.entities["nut_trees"].resource["food_source"], "nuts")


func _lines() -> Array:
	return _world.chronicle.lines_since(-1, 200)
