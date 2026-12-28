extends GutTest
## Chickens and sheep in a pen (#346).

const Animals := preload("res://animals.gd")
const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Looks := preload("res://looks.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440

var _config: Dictionary
var _world: World
var _pen: Place
var _tom: Villager


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_config["animals"]["arrive_chance"] = 0.0
	_config["animals"]["breed_chance"] = 0.0
	_config["weather"]["on"] = false
	_make_world()


func _make_world() -> void:
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")
	_tom = _world.entities["tom"]
	_pen = _build("pen", Vector2(-14, -22))
	_world.animals._open(_pen, _world)
	_give("food", 1000)


func _build(kind: String, at: Vector2) -> Place:
	var site: Place = Construction.begin(kind, at, _world)
	site.finish(Construction.kind(kind)["place"])
	return site


func _give(item: String, count: int) -> void:
	_world.stores._change(_world.entities["food_store"].stock, item, count)


## Midnights of the animals only.
func _nights(count: int) -> void:
	for i in count:
		_world._tick += DAY - _world.calendar.minute_of_day(_world.tick)
		_world.animals.step(_world)


func _field(state: String) -> Place:
	var field := _build("field", Vector2(14, -24))
	field.crop.merge({"state": state, "left": 100, "by": "ana"}, true)
	return field


func test_animals_come_to_an_empty_pen_chickens_first() -> void:
	_config["animals"]["arrive_chance"] = 1.0
	_make_world()
	_nights(1)
	assert_between(_pen.herd["chicken"], 2, 3)
	assert_eq(_pen.herd["sheep"], 0)
	_nights(1)
	assert_between(_pen.herd["sheep"], 2, 3)
	assert_string_ends_with(
		_world.chronicle.lines_since(-1, 9)[0], "chickens were caught for the pen"
	)


func test_they_give_eggs_and_wool_and_the_fence_wears_down() -> void:
	_pen.herd.merge({"chicken": 8, "sheep": 4}, true)
	_nights(4)
	assert_almost_eq(_pen.herd["eggs"], 8.0, 0.01)
	assert_almost_eq(_pen.herd["wool"], 2.4, 0.02)
	assert_almost_eq(_pen.herd["fence"], 0.94, 0.01)
	assert_true(Animals.has_work(_pen, _world))


func test_they_breed_up_to_what_a_pen_holds() -> void:
	_config["animals"]["breed_chance"] = 1.0
	_make_world()
	_pen.herd.merge({"chicken": 2, "sheep": 1}, true)
	_nights(1)
	assert_eq([_pen.herd["chicken"], _pen.herd["sheep"]], [3, 1], "one alone doesn't")
	_nights(20)
	assert_eq(Animals.count_in(_pen), 12)


func test_in_winter_they_eat_fibre_or_starve() -> void:
	_world._tick = 30 * DAY
	_pen.herd.merge({"chicken": 2, "sheep": 3}, true)
	_give("fibre", 2)
	_nights(2)
	assert_eq(_world.stores.used["fibre"], 2)
	_nights(2)
	assert_eq(_pen.herd["sheep"], 3)
	_nights(1)
	assert_eq(_pen.herd["sheep"], 2, "three days without any")
	assert_has(_world.chronicle.lines_since(-1, 99), "A sheep in the pen died of hunger")


func test_meat_in_late_autumn_and_some_always_stay() -> void:
	_world._tick = 25 * DAY + 60
	_pen.herd.merge({"chicken": 4, "sheep": 5, "family": "holt"}, true)
	_nights(6)
	assert_eq([_pen.herd["sheep"], _pen.herd["chicken"]], [3, 3])
	assert_eq(_pen.herd["meat"], 2 * 8 + 2)
	var lines: Array = _world.chronicle.lines_since(-1, 99).filter(
		func(line: String) -> bool: return "slaughtered" in line
	)
	assert_eq(lines, ["The Holts slaughtered a sheep for the winter"], "told once")


func test_a_hungry_village_eats_from_the_herd_too() -> void:
	_pen.herd.merge({"chicken": 0, "sheep": 5}, true)
	_nights(1)
	assert_eq(_pen.herd["sheep"], 5)
	_world.entities["food_store"].stock["food"] = 5
	_nights(1)
	assert_eq(_pen.herd["sheep"], 4)


func test_when_the_fence_breaks_they_eat_a_field_and_someone_minds() -> void:
	_config["animals"]["break_chance"] = 1.0
	_make_world()
	var field := _field("ripe")
	_pen.herd.merge({"chicken": 5, "sheep": 3, "fence": 0.2, "family": "holt"}, true)
	_nights(1)
	assert_eq(_pen.herd["loose"], {"field": field.id, "sheep": 2, "chicken": 2})
	assert_eq(Animals.count_in(_pen), 8, "none are lost")
	assert_gt(_world.feuds.families.get("holt reed", 0.0), 0.0)
	for i in 3:
		_world._tick += 60
		_world.animals.step(_world)
	assert_eq(field.crop["left"], 97)
	var pens: Array = Animals.describe(_world)
	assert_eq(pens[0]["loose"]["field"], field.id)


func _work_until_done(task: Dictionary) -> int:
	_tom.task = task
	for i in 600:
		_world._tick += 1
		_tom.step(_world)
		if not _tom.is_walking() and not _world.animals.step_work(_tom, task, false, _world):
			return i
	fail_test("never done")
	return -1


func test_without_wood_the_fence_waits_and_nobody_is_stuck_with_it() -> void:
	_pen.herd.merge({"chicken": 5, "sheep": 3, "fence": 0.2, "eggs": 0.0, "wool": 0.0}, true)
	var stock: Dictionary = _world.entities["food_store"].stock
	stock.erase("wood")
	var tom: Villager = _world.entities["tom"]
	assert_eq(_world.animals.task_for(tom, _world), {})
	_pen.herd["eggs"] = 9.0
	assert_eq(_world.animals.task_for(tom, _world)["id"], "herd", "there's something to gather")
	_pen.herd["eggs"] = 0.0
	stock["wood"] = 3
	assert_eq(_world.animals.task_for(tom, _world)["id"], "herd", "now it can be mended")


func test_a_farmer_brings_them_back_mends_the_fence_and_gathers() -> void:
	var field := _field("ripe")
	_pen.herd.merge({"chicken": 5, "sheep": 3, "fence": 0.2, "eggs": 7.5, "wool": 4.2}, true)
	_pen.herd["meat"] = 8
	_pen.herd["loose"] = {"field": field.id, "sheep": 1, "chicken": 1}
	_give("wood", 5)
	var before: int = _world.stores.totals(_world)["food"]
	var used: int = _world.stores.used.get("wood", 0)  # from trees on the plots, too
	_tom.job = "farmer"
	var task: Dictionary = _world.animals.task_for(_tom, _world)
	assert_eq(task["target"], _pen.id)
	assert_gt(_work_until_done(task), 60)
	assert_eq(_pen.herd["loose"], {})
	assert_eq([_pen.herd["chicken"], _pen.herd["sheep"]], [6, 4])
	assert_eq(_pen.herd["fence"], 1.0)
	assert_eq(_world.stores.totals(_world)["food"], before + 7 + 8)
	assert_eq(_world.stores.totals(_world)["fibre"], 4)
	assert_eq(_world.stores.used["wood"], used + 1)
	assert_eq(_world.animals.task_for(_tom, _world), {})


func test_loose_ones_are_led_all_the_way_home() -> void:
	var field := _field("ripe")
	_pen.herd.merge({"chicken": 5, "sheep": 3}, true)
	_pen.herd["loose"] = {"field": field.id, "sheep": 1, "chicken": 1}
	_tom.job = "farmer"
	_tom.task = _world.animals.task_for(_tom, _world)
	var led := 0
	for i in 600:
		_world._tick += 1
		_tom.step(_world)
		var is_over: bool = led > 0  # his day ends on the way, and he goes on
		if not _tom.is_walking() and not _world.animals.step_work(_tom, _tom.task, is_over, _world):
			break
		if Looks.doing(_tom, _world) == "lead_animal":
			led += 1
			assert_gt(Animals.loose_from(_pen), 0, "they're with him")
			assert_eq(Animals.doing_text(_pen), "bringing back the animals")
	assert_gt(led, 0)
	assert_eq(Animals.loose_from(_pen), 0)
	assert_eq([_pen.herd["chicken"], _pen.herd["sheep"]], [6, 4])
	assert_eq(_tom.place, _pen.id)
	assert_false(Animals.is_leading(_tom))


func test_the_village_builds_a_pen_once_it_knows_how() -> void:
	_world.remove_place(_pen)
	assert_false(_world.animals.wants_pen(_world))
	_world.techs.known["animal_husbandry"] = 1
	assert_true(_world.animals.wants_pen(_world))
	_give("wood", 200)
	_world.self_build._start_one(_world)
	assert_true("pen_1" in _world.entities)
	assert_false(_world.animals.wants_pen(_world), "it's going up")


func test_pens_are_saved_and_shown_and_can_be_turned_off() -> void:
	_pen.herd.merge({"chicken": 5, "sheep": 3, "eggs": 1.25}, true)
	_pen.herd["loose"] = {"field": "field_1", "sheep": 1, "chicken": 0}
	var copy := Place.new()
	copy.load_state(JSON.parse_string(JSON.stringify(_pen.save_state(), "", true, true)))
	assert_eq(copy.herd, _pen.herd)
	assert_eq(typeof(copy.herd["sheep"]), TYPE_INT)
	assert_eq(
		Messages.snapshot(_world, load("res://speed.gd").new(_config["seconds_per_tick"]))["pens"],
		[
			{
				"place": "pen_1",
				"sheep": 3,
				"chicken": 5,
				"fence": 1.0,
				"loose": {"field": "field_1", "sheep": 1, "chicken": 0}
			}
		]
	)
	_config["animals"]["on"] = false
	_make_world()
	_pen.herd.merge({"chicken": 5}, true)
	_nights(3)
	assert_eq(_pen.herd["eggs"], 0.0)
