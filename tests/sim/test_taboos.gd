extends GutTest
## Taboos, and the monument to mistakes (#342).

const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Goals := preload("res://goals.gd")
const Messages := preload("res://client_messages.gd")
const Mistakes := preload("res://mistakes.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const Taboos := preload("res://taboos.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const BERRIES := "berry_bushes"

var _config: Dictionary
var _world: World
var _tom: Villager


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_config["taboos"]["chance"] = 1.0
	_config["self_build"]["on"] = true
	_make_world()


func _make_world() -> void:
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")
	_tom = _world.entities["tom"]


func _hurt_twice(place: String, first_hour: int, second_hour: int) -> void:
	_world._tick = (first_hour - 6) * 60
	_world.taboos.hurt(place, _world)
	_world._tick = 3 * DAY + (second_hour - 6) * 60
	_world.taboos.hurt(place, _world)


func _midnight(days := 1) -> void:
	for i in days:
		_world._tick += DAY - _world.calendar.minute_of_day(_world.tick)
		_world.taboos.step(_world)


func test_twice_at_the_same_place_within_a_year_starts_one() -> void:
	_world.taboos.hurt(BERRIES, _world)
	assert_eq(_world.taboos.taboos, {})
	_world._tick = 41 * DAY
	_world.taboos.hurt(BERRIES, _world)
	assert_eq(_world.taboos.taboos, {}, "that's more than a year ago")
	_world._tick = 50 * DAY + 8 * 60  # 14:00
	_world.taboos.hurt(BERRIES, _world)
	assert_true(_world.taboos.is_taboo(BERRIES, _world))
	assert_eq(_world.chronicle.history[-1]["kind"], "taboo")
	assert_string_ends_with(_world.chronicle.history[-1]["text"], "berry bushes any more")


func test_both_times_in_the_morning_and_only_the_morning_counts() -> void:
	_hurt_twice(BERRIES, 9, 10)
	assert_true(_world.taboos.is_taboo(BERRIES, _world))
	_world._tick += 5 * 60  # 15:00
	assert_false(_world.taboos.is_taboo(BERRIES, _world))
	assert_eq(
		_world.taboos.texts(_world),
		["nobody goes to the berry bushes in the morning, since people got hurt there"]
	)


func test_never_the_only_place_for_something_and_at_most_three() -> void:
	_hurt_twice("clay_pit", 9, 10)
	assert_eq(_world.taboos.taboos, {}, "it's the only clay")
	for place: String in ["mushroom_glade", "nut_trees", "shell_beach", BERRIES]:
		_hurt_twice(place, 9, 15)
	assert_lte(_world.taboos.taboos.size(), 3)
	var left := _world.entities_of("place").filter(
		func(place: Place) -> bool:
			return place.resource.get("item") == "food" and place.id not in _world.taboos.taboos
	)
	assert_gt(left.size(), 0)


func test_people_go_somewhere_else() -> void:
	var all: Array = _world.entities_of("place").filter(
		func(place: Place) -> bool: return place.resource.get("item") == "food"
	)
	_hurt_twice(BERRIES, 9, 10)
	var others: Array = _world.taboos.keep_away(all, _world)
	assert_eq(others.size(), all.size() - 1)
	assert_does_not_have(others, _world.entities[BERRIES])
	for entry: Dictionary in Goals.menu(_tom, _world):
		if entry["id"] in ["gather", "go_to"]:
			var ids: Array = entry["targets"].map(func(t: Dictionary) -> String: return t["id"])
			assert_does_not_have(ids, BERRIES)
			assert_gt(ids.size(), 2)


func test_it_ends_after_quiet_years_or_when_some_dared() -> void:
	_hurt_twice(BERRIES, 9, 10)
	for villager: Villager in _world.entities_of("villager").slice(0, 3):
		villager.activity = "work"
		villager.place = BERRIES
	_world.taboos.step(_world)
	_midnight()
	assert_eq(_world.taboos.taboos, {})
	assert_string_ends_with(_world.chronicle.lines_since(-1, 99)[-1], "nothing happened")
	_make_world()
	_hurt_twice(BERRIES, 9, 10)
	_midnight(79)
	assert_eq(_world.taboos.taboos.size(), 1)
	_midnight(2)
	assert_eq(_world.taboos.taboos, {})


func test_an_order_costs_a_little_more_and_everything_is_saved() -> void:
	assert_eq(_world.taboos.order_cost(BERRIES, _world), 0.0)
	_hurt_twice(BERRIES, 9, 10)
	assert_eq(_world.taboos.order_cost(BERRIES, _world), 0.1)
	_world.taboos.hurt("forest_1", _world)
	var copy := Taboos.new(_config)
	copy.load_state(JSON.parse_string(JSON.stringify(_world.taboos.save_state())))
	assert_eq(copy.save_state(), _world.taboos.save_state())
	copy.load_state({})
	assert_eq(copy.taboos, {})
	_config["taboos"]["on"] = false
	_make_world()
	_hurt_twice(BERRIES, 9, 10)
	assert_eq(_world.taboos.taboos, {})


func test_after_the_third_mistake_there_is_a_monument() -> void:
	var mistakes: Mistakes = _world.mistakes
	mistakes.harvested(0.6, _world)
	assert_eq(mistakes.lines, [])
	mistakes.harvested(0.3, _world)
	var store: Place = _world.entities["food_store"]
	mistakes.rats_ate(store, 15, _world)
	assert_eq(mistakes.lines.size(), 1)
	mistakes.rats_ate(store, 6, _world)
	mistakes.rats_ate(store, 6, _world)
	assert_eq(mistakes.lines.size(), 2, "once for the same rats")
	assert_false(mistakes.wants_monument(_world))
	var site: Place = Construction.begin("house", Vector2(-14, -20), _world)
	mistakes.stopped(site, 0.4, _world)
	mistakes.stopped(site, 0.7, _world)
	assert_true(mistakes.wants_monument(_world))
	assert_eq(_world.chronicle.history[-1]["text"], "The house was never finished")
	_world.stores._change(store.stock, "stone", 100)
	_world.stores._change(store.stock, "wood", 100)
	site.project["self_started"] = true
	_world.self_build._start_one(_world)
	var monument: Place = _world.entities["monument_1"]
	assert_false(mistakes.wants_monument(_world), "it's going up")
	monument.finish(Construction.kind("monument")["place"])
	var known: Array = Messages.world_static(_world)["places"].filter(
		func(place: Dictionary) -> bool: return place["id"] == "monument_1"
	)
	assert_eq(known[0]["lines"].size(), 3)
	assert_eq(
		known[0]["lines"][0],
		{"date": "spring day 1, year 1", "text": "The harvest of year 1 was ruined"}
	)
	var copy := Mistakes.new(_config)
	copy.load_rows(JSON.parse_string(JSON.stringify(mistakes.save_rows())))
	assert_eq(copy.lines, mistakes.lines)
