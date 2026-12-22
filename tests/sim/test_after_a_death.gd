extends GutTest
## What the rest of the world does with someone who died (#288): see also test_deaths.gd.

const Content := preload("res://content.gd")
const Deaths := preload("res://deaths.gd")
const NewWorld := preload("res://new_world.gd")
const World := preload("res://world.gd")

const DAY := 1440

var _config: Dictionary
var _world: World


func before_each() -> void:
	_config = Content.load_object("config", "world")
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")


func _run(ticks: int) -> void:
	for i in ticks:
		_world.step()


func _die(id: String) -> void:
	_world.deaths._die(_world.entities[id], Deaths.OLD_AGE, _world)


func test_a_request_goes_on_with_the_next_who_wanted_it() -> void:
	_world.requests._post(_world.entities["hanne"], "idea", "A windmill", "To grind.", _world)
	_world.requests.back(_world.entities["tom"], "request-1")
	_die("hanne")
	assert_eq(_world.requests.board.size(), 1)
	assert_eq(_world.requests.board[0]["askers"][0]["villager_id"], "tom")


func test_nobody_keeps_feelings_about_the_dead() -> void:
	_world.relationships.load_rows(
		[["elsie", "hanne", 0.3], ["hanne", "tom", 0.2], ["elsie", "tom", 0.7]]
	)
	_die("hanne")
	assert_eq(_world.relationships.save_rows(), [["elsie", "tom", 0.7]])


func test_only_the_unburied_are_looked_through_each_tick() -> void:
	_die("hanne")
	assert_eq([_world.deaths._waiting.size(), _world.deaths.count_buried()], [1, 0])
	var copy := Deaths.new(_config)
	copy.load_rows(_world.deaths.save_rows())
	assert_eq(copy._waiting.size(), 1)
	_run(DAY + 60)
	assert_eq([_world.deaths._waiting.size(), _world.deaths.count_buried()], [0, 1])
	copy.load_rows(_world.deaths.save_rows())
	assert_eq([copy._waiting.size(), copy.count_buried()], [0, 1])
