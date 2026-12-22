extends GutTest
## Every step of a life that the news has to be able to tell goes in the chronicle (#295).

const BrainLink := preload("res://brain_link.gd")
const Content := preload("res://content.gd")
const Courting := preload("res://courting.gd")
const Memories := preload("res://memories.gd")
const NewWorld := preload("res://new_world.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

var _world: World
var _memories: Memories


func before_each() -> void:
	var config := Content.load_object("config", "world")
	_world = NewWorld.create(config)
	assert_eq(NewWorld.populate(_world), "")
	_memories = Memories.new(_world, BrainLink.new(), config["memory_importance"])


func _lines() -> Array:
	return _world.chronicle.lines_since(-1, 40)


func test_courting_and_an_engagement() -> void:
	var mira: Villager = _world.entities["mira"]
	var tom: Villager = _world.entities["tom"]
	_world.courtship.emit(_world, mira, tom, Courting.STARTED)
	_world.courtship.emit(_world, tom, mira, Courting.GOT_ENGAGED)
	_world.courtship.emit(_world, tom, mira, Courting.TURNED_DOWN)
	assert_eq(
		_lines(),
		[
			"Mira asked Tom to court, and they're a couple now",
			"Tom proposed to Mira, and they're engaged now",
		]
	)


func test_coming_of_age_only_once() -> void:
	var elsie: Villager = _world.entities["elsie"]
	for age: float in [15.0, 16.0, 17.0]:
		elsie.age = age
		_world.birthday.emit(_world, elsie)
	assert_eq(_lines(), ["Elsie came of age"])


func test_a_burial() -> void:
	_world.deaths._die(_world.entities["hanne"], "old_age", _world)
	for i in 3 * 1440:
		_world.step()
	assert_has(_lines(), "The village buried Hanne Fenn")
	assert_eq(_lines().count("The village buried Hanne Fenn"), 1)
