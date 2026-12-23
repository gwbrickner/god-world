extends GutTest
## People plant trees when a wood runs low (#351).

const Content := preload("res://content.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440

var _world: World
var _forest: Place
var _tom: Villager


func before_each() -> void:
	var config := Content.load_object("config", "world").duplicate(true)
	config["weather"]["on"] = false
	_world = NewWorld.create(config)
	assert_eq(NewWorld.populate(_world), "")
	_forest = _world.entities["forest_1"]
	_tom = _world.entities["tom"]
	_tom.job = "woodcutter"
	_tom.position = _world.spots_at("forest_1")[0]
	_tom.place = "forest_1"


func _plant() -> void:
	for i in 60:
		assert_true(_world.planting.spend(_tom, _world), "minute %d" % i)


func _midnights(count: int) -> void:
	for i in count:
		_world._tick += DAY - _world.calendar.minute_of_day(_world.tick)
		_world.planting.step(_world)


func test_a_planted_tree_belongs_to_the_forest_a_year_later() -> void:
	_forest._set_left(200.0)
	_plant()
	assert_false(_world.planting.spend(_tom, _world), "one a day")
	_midnights(39)
	assert_eq([_forest.resource["amount"], _forest.left], [600.0, 200.0])
	_midnights(1)
	assert_eq([_forest.resource["amount"], _forest.left], [605.0, 205.0])
	assert_almost_eq(_forest.resource["regrow_per_day"], 30.25, 0.0001)
	var lines: Array = _world.chronicle.lines_since(-1, 100)
	assert_has(lines, "Tom planted young trees in the forest. They'll be big next year")


func test_only_when_it_runs_low_and_only_who_works_with_wood() -> void:
	assert_false(_world.planting.spend(_tom, _world), "it's full")
	_forest._set_left(200.0)
	_tom.job = "scholar"
	assert_false(_world.planting.spend(_tom, _world))
	_tom.job = "gatherer"
	assert_true(_world.planting.spend(_tom, _world))
	_world._tick = 32 * DAY
	assert_false(_world.planting.spend(_tom, _world), "in winter the ground is hard")


func test_a_forest_does_not_grow_forever() -> void:
	_forest._set_left(200.0)
	_world.planting._rules["plant_most"] = 1.01  # room for one tree
	_plant()
	_midnights(1)
	assert_true(_world.planting.spend(_tom, _world), "605 and one more is 610, over 606")
	_world.planting._rules["plant_most"] = 1.005
	assert_false(_world.planting.spend(_tom, _world))


func test_it_goes_on_after_a_save() -> void:
	_forest._set_left(200.0)
	_plant()
	var saved: Dictionary = JSON.parse_string(
		JSON.stringify(_world.planting.save_state(), "", true, true)
	)
	var before := _world.planting.save_state().duplicate(true)
	_world.planting.load_state(saved)
	assert_eq(_world.planting.save_state(), before)
