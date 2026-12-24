extends GutTest
## A village grows no faster than its food (#351).

const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const FoodYear := preload("res://food_year.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const VillageNeeds := preload("res://village_needs.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440

var _world: World
var _year: FoodYear


func before_each() -> void:
	_world = NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(_world), "")
	_year = _world.food_year


## A whole year with the same day over and over, in people fed: what one eats is 1.
func _live_on(crops: float, wild: float, lost: float) -> void:
	var eats := FoodYear._eaten(_world) / FoodYear.DAYS
	_year.days.clear()
	for i in FoodYear.DAYS:
		var day := {"crops": crops, "wild": wild, "lost": lost}
		for what: String in day:
			day[what] = roundi(day[what] * eats * 100.0) / 100.0
		_year.days.append(day)


func test_the_stores_count_what_comes_in_and_what_is_lost() -> void:
	var tom: Villager = _world.entities["tom"]
	var store: Place = _world.entities["food_store"]
	var filled: int = _world.stores.food_today["wild"]
	_world.stores.make(tom, "food", 2, "crops")
	_world.stores.make(tom, "food", 1, "fish")
	_world.stores.make(tom, "wood", 1)
	_world.stores.use(tom, "food", 1)  # eaten
	_world.stores.use(store, "food", 3)  # spoiled
	var today: Dictionary = _world.stores.food_today
	var each: int = today["wild"] - filled
	assert_gt(each, 0)
	assert_eq([today["crops"], today["lost"]], [2 * each, 3 * each])
	_world._tick = DAY - _world.calendar.minute_of_day(0)
	_year.step(_world)
	assert_eq(_year.days.size(), 1)
	assert_eq(_world.stores.food_today, {"crops": 0, "wild": 0, "lost": 0})


func test_in_the_first_year_there_is_nothing_to_go_by() -> void:
	assert_false(_year.is_known())
	assert_true(_year.has_room_for(5, _world))


func test_children_and_boats_wait_for_food_that_would_feed_them_too() -> void:
	_live_on(6.0, 6.0, 0.9)  # for 11 people, and 10 with a tenth to spare
	assert_eq(_year.feeds(_world), 10)
	assert_true(_year.has_room_for(2, _world), "there are 8")
	assert_false(_year.has_room_for(3, _world))
	_world.births.on_the_way.append({"house": "holt_house"})
	assert_false(_year.has_room_for(2, _world), "one is on the way")


func test_they_say_so_once_a_season() -> void:
	_live_on(2.0, 2.0, 0.0)
	var said := func() -> int:
		return (
			_world
			. chronicle
			. lines_since(-1, 99)
			. filter(func(line: String) -> bool: return "They wait with more" in line)
			. size()
		)
	for i in 5:
		assert_false(_year.has_room_for(1, _world))
	assert_eq(said.call(), 1)
	_world._tick += 11 * DAY
	_year.has_room_for(1, _world)
	assert_eq(said.call(), 2)


func test_fields_go_by_what_the_wild_does_not_give() -> void:
	_live_on(0.0, 30.0, 0.0)
	assert_eq(_year.fields_needed(_world), 0)
	_live_on(0.0, 6.0, 0.0)
	var some := _year.fields_needed(_world)
	assert_gt(some, 1)
	_live_on(0.0, 6.0, 2.0)
	assert_gt(_year.fields_needed(_world), some, "a third gets lost")
	_world.entities["food_store"].stock["food"] = 5
	var most := 4  # one for every two of the 8 people
	var wanted := mini(_year.fields_needed(_world), most)
	assert_eq(VillageNeeds.fields_wanted(_world), wanted)
	_year.days.clear()
	assert_eq(VillageNeeds.fields_wanted(_world), 3, "one for every three")


func _fill_the_stores(food: int) -> void:
	for counts: Dictionary in [_world.entities["food_store"].stock, _world.stores.made]:
		counts["food"] = food


func test_with_more_than_a_year_in_store_nobody_waits() -> void:
	_live_on(4.0, 4.0, 0.0)  # for 7 people with some to spare, and there are 8
	_fill_the_stores(900)
	assert_lt(_world.farming.days_of_food(_world), 50.0)
	assert_false(_year.has_room_for(1, _world))
	assert_true(_world.farming.needs_crops(_world), "one more field, so that they can grow")
	_fill_the_stores(5000)
	assert_true(_year.has_room_for(1, _world))
	assert_eq(VillageNeeds._short_of_food("field", _world), "", "and no more fields")


func test_they_plant_every_spring_and_half_with_full_stores() -> void:
	for i in 12:
		var site := Construction.begin(
			"field", Construction.find_site("field", null, _world), _world
		)
		site.finish(Construction.kind("field")["place"])
	assert_eq(_year.fields_to_plant(_world), 12, "all of them in the first year")
	_live_on(4.0, 4.0, 1.0)
	var needed := _year.fields_needed(_world)
	assert_between(needed, 2, 11)
	assert_eq(_planted_in_spring(), needed)
	_fill_the_stores(5000)
	assert_eq(_planted_in_spring(), ceili(needed / 2.0))
	_live_on(0.0, 100.0, 0.0)
	assert_eq(_planted_in_spring(), 1, "never none")


## How many they'd plant, one after the other.
func _planted_in_spring() -> int:
	var fields: Array = _world.farming.fields(_world)
	for field: Place in fields:
		field.crop = {"state": "empty", "minutes": 0.0, "tended": 0, "left": 0}
	for field: Place in fields:
		_world._tick += 1
		if _world.farming.has_work(field, _world):
			field.crop["state"] = "growing"
	return fields.filter(func(f: Place) -> bool: return f.crop["state"] == "growing").size()


func test_it_is_saved() -> void:
	_world.stores.make(_world.entities["tom"], "food", 3, "crops")
	for i in 5:
		_world._tick += DAY - _world.calendar.minute_of_day(_world.tick)
		_year.step(_world)
	_world.stores.make(_world.entities["tom"], "food", 2, "crops")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_year.save_state(_world)))
	var copy := FoodYear.new(Content.load_object("config", "world"))
	copy.load_state(saved)
	assert_eq(copy.days, _year.days)
	assert_eq(FoodYear.today_from(saved), _world.stores.food_today)
	copy.load_state({})
	assert_eq(copy.days, [])
