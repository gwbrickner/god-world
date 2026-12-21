extends GutTest
## The soak test's checker has to notice a broken world.

const Content := preload("res://content.gd")
const NewWorld := preload("res://new_world.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DIR := "user://gut_invariant_saves"

var _world: World
var _tom: Villager
var _invariants: RefCounted


class Forgetful:
	extends "res://villager.gd"

	func load_state(state: Dictionary) -> void:
		super(state)
		age += 1


func before_each() -> void:
	var script: GDScript = load(get_script().resource_path.get_base_dir() + "/invariants.gd")
	_world = _empty_world()
	assert_eq(NewWorld.populate(_world), "")
	_tom = _world.entities["tom"]
	_invariants = script.new(DIR, _empty_world)


func after_each() -> void:
	for file in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(file))
	DirAccess.remove_absolute(DIR)


func _empty_world() -> World:
	return NewWorld.create(Content.load_object("config", "world"))


func _assert_caught(expected: Array[String]) -> void:
	var problems: PackedStringArray = _invariants.check(_world)
	assert_gt(problems.size(), 0)
	for text in expected:
		assert_string_contains("\n".join(problems), text)


func test_a_healthy_world_passes() -> void:
	for i in 5:
		assert_eq(_invariants.check(_world), PackedStringArray())
		assert_ne(_invariants.reloaded, _world, "a fresh copy to carry on with")
		_world = _invariants.reloaded
		for j in 60:
			_world.step()


func test_a_villager_off_the_island_is_caught() -> void:
	_tom.position = Vector2(_world.island_radius + 1.0, 0.0)
	_assert_caught(["tom", "outside the island"])


func test_a_villager_inside_a_building_is_caught() -> void:
	_tom.position = _world.entities["food_store"].position
	_assert_caught(["tom", "inside food_store"])


func test_needs_out_of_range_are_caught() -> void:
	_tom.needs["hunger"] = 101.0
	_assert_caught(["tom", "hunger"])


func test_time_going_backward_is_caught() -> void:
	_world.step()
	_world.step()
	_invariants.check(_world)
	var earlier := _empty_world()
	NewWorld.populate(earlier)
	earlier.step()
	_world = earlier
	_assert_caught(["backward"])


func test_a_save_that_loses_something_is_caught() -> void:
	var forgetful_world := func() -> World:
		var world := _empty_world()
		world.register_kind("villager", Forgetful.new)
		return world
	_invariants._new_world = forgetful_world
	var problems: PackedStringArray = _invariants.check(_world)
	assert_eq(problems.size(), 8)
	assert_string_contains("\n".join(problems), "save and load changed tom")


func test_an_activity_nobody_chose_is_caught() -> void:
	_tom.activity = "fly"
	_assert_caught(["tom is doing fly"])


func test_an_order_that_is_not_on_the_menu_is_caught() -> void:
	_tom.activity = "go_to"
	_tom.order = {"id": "go_to", "target": "well", "until_tick": 0}
	assert_eq(_invariants.check(_world), PackedStringArray())
	_tom.order["target"] = "moon"
	_assert_caught(["tom is doing go_to under the order"])
	_tom.order["target"] = "well"
	_tom.activity = "eat"
	_assert_caught(["tom is doing eat under the order"])


func test_a_goal_that_is_not_on_the_menu_is_caught() -> void:
	_tom.goals = [{"id": "talk_to", "target": "mira", "is_reached": false}]
	assert_eq(_invariants.check(_world), PackedStringArray())
	_tom.goals[0]["target"] = "tom"
	_assert_caught(["tom plans"])


func test_goods_that_do_not_add_up_are_caught() -> void:
	_world.stores.make(_tom, "wood", 3)
	assert_eq(_invariants.check(_world), PackedStringArray())
	_tom.carrying["wood"] = 4
	_assert_caught(["3 of wood were made"])
	_tom.carrying["wood"] = -1
	_assert_caught(["tom has -1 of wood"])


func test_goods_promised_twice_are_caught() -> void:
	var held := {"place": "food_store", "item": "wood", "count": 1, "until_tick": 60}
	_world.stores.make(_tom, "wood", 1)
	_tom.place = "food_store"
	_world.stores.put(_tom, "wood", 1, _world)
	_tom.reserved = held
	assert_eq(_invariants.check(_world), PackedStringArray())
	_world.entities["ana"].reserved = held
	_assert_caught(["food_store has less wood than is reserved"])
