extends GutTest
## People plant trees when a wood runs low (#351), as seedlings since trees stand by themselves
## (#727). What an older save has planted grows up, too, see test_wild_harvest.gd.

const Content := preload("res://content.gd")
const NewWorld := preload("res://new_world.gd")
const Villager := preload("res://villager.gd")
const Wilds := preload("res://wilds.gd")
const World := preload("res://world.gd")

const DAY := 1440

var _world: World
var _tom: Villager


func before_each() -> void:
	var config := Content.load_object("config", "world").duplicate(true)
	config["weather"]["on"] = false
	_world = NewWorld.create(config)
	assert_eq(NewWorld.populate(_world), "")
	_tom = _world.entities["tom"]
	_tom.job = "woodcutter"


## Somebody felled six trees out of ten.
func _thin_out() -> void:
	var trees := _trees()
	for i in trees.size():
		if i % 10 < 6:
			_world.wilds.remove(trees[i], Wilds.FELLED)
	_world.wilds.harvest.recount(_world)


func _trees() -> Array:
	return _world.wilds.things.keys().filter(
		func(number: int) -> bool: return _world.wilds.is_tree(number)
	)


## Tom goes there and plants. Whether he does.
func _plants() -> bool:
	for i in 200:
		if not _world.planting.spend(_tom, _world):
			return i > 0
		while _tom.is_walking():
			_tom.step(_world)
	return false


func test_young_trees_come_up_where_somebody_planted_them() -> void:
	_thin_out()
	var before := _trees()
	assert_true(_plants())
	var new := _trees().filter(func(number: int) -> bool: return number not in before)
	assert_between(new.size(), 1, 3)
	for number: int in new:
		assert_eq(_world.wilds.things[number].slice(Wilds.SIZE, Wilds.DAY), [0, 0], "a seedling")
		assert_lt(_world.wilds.spot_of(number).distance_to(_tom.position), 10.0)
	assert_false(_world.planting.spend(_tom, _world), "once a day")
	var lines: Array = _world.chronicle.lines_since(-1, 100)
	assert_has(lines, "Tom planted young trees in the forest")


func test_only_when_it_runs_low_and_only_who_works_with_wood() -> void:
	assert_false(_world.planting.spend(_tom, _world), "there are plenty")
	_thin_out()
	_tom.job = "scholar"
	assert_false(_world.planting.spend(_tom, _world))
	_tom.job = "gatherer"
	assert_true(_world.planting.spend(_tom, _world))
	_world._tick = 32 * DAY
	assert_false(_world.planting.spend(_tom, _world), "in winter the ground is hard")


func test_it_goes_on_after_a_save() -> void:
	_thin_out()
	assert_true(_plants())
	var saved: Dictionary = JSON.parse_string(
		JSON.stringify(_world.planting.save_state(), "", true, true)
	)
	var before := _world.planting.save_state().duplicate(true)
	_world.planting.load_state(saved)
	assert_eq(_world.planting.save_state(), before)
