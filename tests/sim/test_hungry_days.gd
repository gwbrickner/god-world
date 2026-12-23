extends GutTest
## Whom the village needs first while food is short (#351).

const Content := preload("res://content.gd")
const Jobs := preload("res://jobs.gd")
const NewWorld := preload("res://new_world.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

var _world: World
var _workers: Array


func before_each() -> void:
	_world = NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(_world), "")
	_workers = _world.entities_of("villager").filter(_world.routine.work.is_worker)
	for villager: Villager in _workers:
		villager.job = ""


## The first job that somebody is needed for, with food for so many days and three places for
## builders.
func _first_need(days: float) -> String:
	var stock: Dictionary = _world.entities["food_store"].stock
	stock.clear()
	stock.merge({"tool": 9, "food": 100})
	var a_basket: float = _world.farming.days_of_food(_world) / 100.0
	stock["food"] = roundi(days / a_basket)
	var totals: Dictionary = _world.stores.totals(_world)
	var jobs: Jobs = _world.routine.work._jobs
	return jobs._badly_needed({"builder": 3}, totals, _workers, _workers, _world)[0]


func test_below_five_days_somebody_brings_food_before_they_build() -> void:
	assert_true(Jobs.brings_food(_first_need(4.5)), "or the stores run empty while they build")
	assert_true(Jobs.brings_food(_first_need(1.0)))


func test_with_more_than_that_they_build() -> void:
	assert_eq(_first_need(5.5), "builder")
	assert_eq(_first_need(12.0), "builder")
