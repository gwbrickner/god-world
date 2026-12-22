extends GutTest
## Evenings at the well, and habits (#320).

const Content := preload("res://content.gd")
const Habits := preload("res://habits.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440

var _config: Dictionary
var _world: World
var _tom: Villager


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	for hazard: String in ["accidents", "sickness"]:
		_config[hazard]["on"] = false
	_make_world()


func _make_world() -> void:
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")
	_tom = _world.entities["tom"]


func _run_to(minute: int) -> void:
	_world.step()
	while _world.calendar.minute_of_day(_world.tick) != minute:
		_world.step()


func _at_the_well() -> Array:
	return _world.entities_of("villager").filter(
		func(v: Villager) -> bool: return v.place == "well" and not v.is_walking()
	)


func test_some_come_to_the_well_on_some_evenings_and_go_home_to_bed() -> void:
	var nights := []
	var most := 0
	for night in 8:
		_run_to(20 * 60 + 45)
		nights.append(_at_the_well().size())
		_run_to(23 * 60)
		most = maxi(most, _at_the_well().size())
	assert_gt(nights.max(), 2, "%s" % [nights])
	assert_lt(nights.min(), 7, "%s" % [nights])
	assert_eq(most, 0, "everyone is in bed")


func test_the_lonely_and_those_with_friends_there_come_more_often() -> void:
	_tom.set_need("social", 100.0)
	assert_almost_eq(_world.evenings.chance(_tom, _world), 0.35, 0.001)
	_tom.set_need("social", 0.0)
	assert_almost_eq(_world.evenings.chance(_tom, _world), 0.65, 0.001)
	var mira: Villager = _world.entities["mira"]  # they're married
	mira.is_out = true
	mira.evening_day = _world.calendar.days_elapsed(_world.tick)
	assert_almost_eq(_world.evenings.chance(_tom, _world), 0.9, 0.001)


func test_turned_off_nobody_gathers() -> void:
	_config["evenings"]["on"] = false
	_make_world()
	for i in 3 * DAY:
		_world.step()
		assert_false(_world.evenings.is_evening(_world))
	assert_eq(_tom.evening_day, -1)


## The same thing at about this minute, on each of these days.
func _do(days: Array, minute: int, id := "go_to", target := "well") -> void:
	for day: int in days:
		_world._tick = day * DAY + minute - _world.calendar.minute_of_day(0)
		_world.habits.note(_tom, id, target, _world)


func test_eight_of_ten_days_at_about_the_same_time_make_a_habit() -> void:
	_do([1, 2, 3, 5, 6, 7, 8], 1200)
	assert_eq(_tom.habits, [])
	_do([9], 1230)
	assert_eq(Habits.texts(_tom, _world), ["goes to the well at dusk"])
	assert_eq(
		Messages.villager_detail(_world, "m", "tom")["villager"]["habits"],
		Habits.texts(_tom, _world)
	)


func test_other_times_do_not_count_together() -> void:
	_do([1, 2, 3, 4], 1200)
	_do([5, 6, 7, 8], 600)
	assert_eq(_tom.habits, [])


func test_at_most_two() -> void:
	for id: String in ["mira", "elsie", "ana"]:
		_do(range(1, 9), 1100, "talk_to", id)
		_world._tick = 0
	assert_eq(_tom.habits.size(), 2)
	assert_eq(Habits.texts(_tom, _world)[0], "goes to see Mira after work")


func test_a_habit_is_done_without_a_plan_and_ends_after_a_week_without() -> void:
	_do(range(1, 9), 1080, "go_to", "berry_bushes")
	_world._tick = 9 * DAY - _world.calendar.minute_of_day(0)
	var reached := []
	_world.goal_reached.connect(
		func(_w: World, v: Villager, _g: Dictionary) -> void: reached.append(v.id)
	)
	_run_to(19 * 60)
	assert_eq(_tom.habits[0]["last_day"], 9, "done again")
	assert_does_not_have(reached, "tom", "no memory of it")
	_world._tick = 17 * DAY + 350 - _world.calendar.minute_of_day(0)
	_run_to(361)
	assert_eq(_tom.habits, [])


func test_a_plan_comes_first() -> void:
	_do(range(1, 9), 1080, "go_to", "berry_bushes")
	_world._tick = 9 * DAY + 1070 - _world.calendar.minute_of_day(0)
	_tom.planned_day = _world.calendar.days_elapsed(_world.tick)
	_tom.goals = [{"id": "go_to", "target": "nut_trees", "is_reached": false}]
	assert_false(_tom.goals[0].has("is_habit"))
	_world.step()
	assert_eq(_tom.goals[0]["target"], "nut_trees")


func test_evenings_make_no_more_talks_than_before() -> void:
	var talks := [0, 0]
	for i in 2:
		_config["evenings"]["on"] = i == 1
		_make_world()
		_world.talk_started.connect(
			func(_w: World, _a: Villager, _b: Villager) -> void: talks[i] += 1
		)
		for tick in 10 * DAY:
			_world.step()
	assert_lt(talks[1], talks[0] * 1.15, "%s" % [talks])


func test_they_are_saved_and_older_saves_have_none() -> void:
	_do(range(1, 9), 1200)
	_tom.is_out = true
	var state: Dictionary = JSON.parse_string(JSON.stringify(_tom.save_state(), "", true, true))
	var copy := Villager.new()
	copy.load_state(state)
	assert_eq(copy.save_state(), _tom.save_state())
	for field: String in ["pastimes", "habits", "evening_day", "is_out"]:
		state.erase(field)
	copy = Villager.new()
	copy.load_state(state)
	assert_eq([copy.pastimes, copy.habits, copy.evening_day, copy.is_out], [[], [], -1, false])
