extends GutTest
## Bakers and their bread (#304).

const BrainLink := preload("res://brain_link.gd")
const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Items := preload("res://items.gd")
const Jobs := preload("res://jobs.gd")
const Meals := preload("res://meals.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const Thoughts := preload("res://thoughts.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440

var _world: World
var _store: Place


func before_each() -> void:
	var config := Content.load_object("config", "world").duplicate(true)
	for hazard: String in ["weather", "rats", "geese", "sickness", "accidents"]:
		config[hazard]["on"] = false
	config["self_build"]["on"] = false
	_world = NewWorld.create(config)
	assert_eq(NewWorld.populate(_world), "")
	_store = _world.entities["food_store"]


func _stock(item: String, count: int) -> void:
	for counts: Dictionary in [_store.stock, _world.stores.made]:
		counts[item] = counts.get(item, 0) + count


func _build_bakery() -> Place:
	var site := Construction.begin(
		"bakery", Construction.find_site("bakery", _store, _world), _world
	)
	site.finish(Construction.kind("bakery")["place"])
	return site


func _bakers() -> Array:
	return _world.entities_of("villager").filter(
		func(villager: Villager) -> bool: return villager.job == "baker"
	)


func test_there_is_no_baker_before_a_bakery_stands() -> void:
	_stock("food", 1500)
	for i in 2 * DAY:
		_world.step()
	assert_eq(_bakers(), [])
	assert_eq(_world.stores.made.get("bread", 0), 0)


func test_once_it_stands_somebody_bakes_and_people_eat_it() -> void:
	_stock("food", 1500)
	_build_bakery()
	var was_baker := false
	for i in 5 * DAY:
		_world.step()
		was_baker = was_baker or not _bakers().is_empty()
	assert_true(was_baker)
	assert_gt(_world.stores.made.get("bread", 0), 0)
	assert_gt(_world.stores.used.get("bread", 0), 0)
	var kinds := {}
	for villager: Villager in _world.entities_of("villager"):
		kinds.merge(_world.diet.eaten(villager, _world))
	assert_has(kinds, "bread", "a kind of food of its own")


func test_nobody_bakes_while_food_is_short() -> void:
	_build_bakery()
	assert_true(_world.farming.is_food_short(_world))
	assert_eq(_world.routine.work._jobs._lowest_item("baker", {}, _world), "")


func test_bread_keeps_longer() -> void:
	_store.stock = {"food": 1000, "bread": 1000}
	_world.stores.made["food"] = 1000
	_world.stores.made["bread"] = 1000
	_world._tick = DAY - _world.calendar.minute_of_day(0)
	_world.stores.step(_world)
	var lost := {"food": 1000 - _store.stock["food"], "bread": 1000 - _store.stock["bread"]}
	assert_almost_eq(float(lost["bread"]), lost["food"] * 0.4, 1.0)


func test_baked_food_is_not_new_food() -> void:
	_stock("food", 100)
	var bakery := _build_bakery()
	var tom: Villager = _world.entities["tom"]
	tom.place = bakery.id
	tom.carrying = {"food": 4}
	tom.food_from["fish"] = 4
	var before: Dictionary = _world.stores.food_today.duplicate()
	var task := {
		"id": "craft", "target": bakery.id, "recipe": "bread", "until_tick": 0, "minutes": 59.9
	}
	_world.stores.made["food"] += 4
	preload("res://crafting.gd").step(tom, task, false, _world)
	assert_eq(tom.carrying, {"bread": 5})
	assert_eq(tom.food_from, {} as Dictionary[String, int])
	assert_eq(_world.stores.food_today["wild"], before["wild"] + 40, "only the fifth loaf is new")
	assert_eq(_world.stores.food_today["crops"], before["crops"])


func test_what_is_made_comes_first_at_a_meal() -> void:
	assert_eq(Items.foods(), ["bread", "food"])
	var tom: Villager = _world.entities["tom"]
	tom.carrying = {"bread": 1}
	Meals.bite(tom, 5.0, _world)
	assert_eq(_world.diet.eaten(tom, _world), {"bread": 1})


func test_a_household_keeps_no_more_because_there_is_bread() -> void:
	_store.stock = {"food": 500, "bread": 500}
	var house: Place = _world.entities["holt_house"]
	house.stock = {}
	_world.belongings._fill(house, _world)
	assert_eq(house.stock, {"bread": 6}, "two for each of the three Holts")
	house.stock = {"food": 5}
	_world.belongings._fill(house, _world)
	assert_eq(house.stock, {"food": 5, "bread": 1})


func test_nobody_reads_about_bread_that_nobody_knows() -> void:
	_store.stock = {}
	var thoughts := Thoughts.new(BrainLink.new(), Content.load_object("config", "world"))
	assert_eq(thoughts._stores(_world), {"food": 0})
	_store.stock = {"bread": 3}
	assert_eq(thoughts._stores(_world), {"food": 0, "bread": 3})
