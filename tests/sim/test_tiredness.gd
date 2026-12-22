extends GutTest
## Tiredness (#316): long days, short nights and hunger add up, and usual days don't.

const Content := preload("res://content.gd")
const NewWorld := preload("res://new_world.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440

var _world: World
var _tom: Villager


func before_each() -> void:
	_world = NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(_world), "")
	_world.accidents.is_on = false
	_tom = _world.entities["tom"]


## A night's end, after this many hours of each.
func _morning(worked: float, slept: float, hungry := 0.0) -> void:
	_tom.minutes_worked = roundi(worked * 60)
	_tom.minutes_slept = roundi(slept * 60)
	_tom.minutes_hungry = roundi(hungry * 60)
	_world.tiredness._add_up(_tom, _world)


func test_ten_usual_days_tire_nobody() -> void:
	for i in 10 * DAY:
		_world.step()
	for villager: Villager in _world.entities_of("villager"):
		assert_eq(villager.tiredness, 0.0, villager.name)


func test_the_day_is_counted_and_added_up_once_in_the_morning() -> void:
	while _world.calendar.minute_of_day(_world.tick) != 359:
		_world.step()
	_world.step()
	assert_eq(_tom.minutes_worked + _tom.minutes_slept, 0, "a new day")
	for i in DAY - 1:
		_world.step()
	assert_between(_tom.minutes_worked, 6 * 60, 9 * 60)
	assert_between(_tom.minutes_slept, 6 * 60, 9 * 60)  # without lamp oil, bed is at 21:30


func test_long_days_add_up_and_sleep_pays_back() -> void:
	for i in 3:
		_morning(13, 6)
	assert_almost_eq(_tom.tiredness, 3 * 0.23, 0.001)
	var before := _tom.tiredness
	_morning(8, 8)
	assert_almost_eq(_tom.tiredness, before - 0.16, 0.001, "over several days, not in one")
	for i in 6:
		_morning(8, 8)
	assert_eq(_tom.tiredness, 0.0)


func test_a_usual_week_stays_at_nothing_and_twelve_hour_days_add_up_slowly() -> void:
	for i in 7:
		_morning(8, 8)
		assert_eq(_tom.tiredness, 0.0)
	for i in 7:
		_morning(12, 8)
	assert_between(_tom.tiredness, 0.2, 0.35, "a week of them")


func test_short_nights_and_hunger_add_up_too() -> void:
	_morning(8, 4)
	assert_gt(_tom.tiredness, 0.1)
	var before := _tom.tiredness
	_morning(8, 7.5, 16)
	assert_gt(_tom.tiredness, before)


func test_the_tired_work_slower_down_to_a_floor() -> void:
	_tom.job = "builder"
	assert_eq(_world.routine.work_pace(_tom, _world), 1.0)
	_tom.tiredness = 0.5
	assert_almost_eq(_world.routine.work_pace(_tom, _world), 0.85, 0.0005)
	_tom.tiredness = 7.0
	assert_almost_eq(_world.routine.work_pace(_tom, _world), 0.7, 0.0005)


func test_working_for_the_god_counts() -> void:
	_world._tick = 1000
	_tom.minutes_worked = 0
	_tom.activity = "wander"
	_tom.order = {"id": "gather", "target": "forest_1", "until_tick": 0}
	_world.tiredness.step(_world)
	assert_eq(_tom.minutes_worked, 1)
	_tom.order = {"id": "go_to", "target": "well", "until_tick": 0}
	_world.tiredness.step(_world)
	assert_eq(_tom.minutes_worked, 1)
