extends GutTest
## Thinking by personality (decision 0034).

const Content := preload("res://content.gd")
const Curiosity := preload("res://curiosity.gd")
const Villager := preload("res://villager.gd")

const TICKS := 4000

var _curiosity: Curiosity


func before_each() -> void:
	var config := Content.load_object("config", "world")
	config["thinking"]["trait_scale"] = {"min": 0.5, "max": 1.5}
	_curiosity = Curiosity.new(config)


func _villager(curious: float, driven: float) -> Villager:
	var villager := Villager.new()
	villager.id = "someone"
	villager.traits = {"brave": 1.0, "kind": 1.0, "curious": curious, "driven": driven}
	return villager


func test_the_curious_and_the_driven_think_more() -> void:
	assert_eq(_curiosity.scale(_villager(0.0, 0.0)), 0.5)
	assert_eq(_curiosity.scale(_villager(0.5, 0.5)), 1.0)
	assert_eq(_curiosity.scale(_villager(0.0, 1.0)), 1.0)
	assert_eq(_curiosity.scale(_villager(1.0, 1.0)), 1.5)


func test_how_often_something_is_worth_a_thought() -> void:
	for case: Array in [[1.0, 1.0], [0.5, 2.0 / 3.0], [0.0, 1.0 / 3.0]]:
		var villager := _villager(case[0], case[0])
		var count := 0
		for tick in TICKS:
			count += int(_curiosity.is_worth_a_thought(villager, tick))
		assert_almost_eq(count / float(TICKS), case[1], 0.03, "traits at %s" % case[0])


func test_it_is_the_same_every_time() -> void:
	var villager := _villager(0.4, 0.4)
	for tick in 50:
		var first := _curiosity.is_worth_a_thought(villager, tick)
		assert_eq(_curiosity.is_worth_a_thought(villager, tick), first)


func test_thoughts_a_day() -> void:
	assert_eq(_curiosity.daily(2, _villager(0.0, 0.0)), 1)
	assert_eq(_curiosity.daily(2, _villager(0.5, 0.5)), 2)
	assert_eq(_curiosity.daily(2, _villager(1.0, 1.0)), 3)
	assert_eq(_curiosity.daily(0, _villager(1.0, 1.0)), 0)
