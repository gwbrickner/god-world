extends GutTest
## Low tide treasure (#343).

const Content := preload("res://content.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Speed := preload("res://speed.gd")
const Tide := preload("res://tide.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440

var _config: Dictionary
var _world: World
var _tom: Villager


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_make_world()


func _make_world() -> void:
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")
	_tom = _world.entities["tom"]


## Goes to the start of the next extra-low tide.
func _next_tide() -> void:
	for i in 60 * DAY:
		_world._tick += 1
		_world.tide.step(_world)
		if not _world.tide.finds.is_empty():
			return
	fail_test("no tide")


func _free(at_beach := false) -> void:
	_tom.goals.clear()
	_tom.position = _world.entities["shell_beach"].position + Vector2(10, 0)
	if at_beach:
		_tom.place = Tide.BEACH
	_world.stores._change(_world.entities["food_store"].stock, "food", 1000)


func test_about_three_a_season_by_daylight_and_a_few_finds_each() -> void:
	var tides := 0
	for day in 400:
		var at := _world.tide.begins_at(day, _world)
		if at >= 0:
			tides += 1
			assert_between(at, 8 * 60, 19 * 60)
			_world.tide._uncover(day, _world)
			assert_between(_world.tide.finds.size(), 1, 3)
	assert_between(tides, 90, 150)


func test_the_finds_are_gone_when_the_water_comes_back() -> void:
	_next_tide()
	assert_true(_world.tide.is_low(_world))
	var speed := Speed.new(_config["seconds_per_tick"])
	assert_eq(Messages.snapshot(_world, speed)["tide"], "low")
	for i in 3 * 60:
		_world._tick += 1
		_world.tide.step(_world)
	assert_eq(_world.tide.finds, [])
	assert_does_not_have(Messages.snapshot(_world, speed), "tide")


func test_someone_near_goes_and_brings_it_along() -> void:
	_next_tide()
	_world.tide.finds.assign([{"who": "", "item": "ore", "count": 2}])
	_free()
	assert_true(_world.tide.spend(_tom, _world))
	assert_eq(_tom.destination, Tide.BEACH)
	var lise: Villager = _world.entities["lise"]
	lise.position = _tom.position
	assert_false(_world.tide.spend(lise, _world), "that one is his")
	for i in 60:
		_world._tick += 1
		_tom.step(_world)
		if not _tom.is_walking():
			break
	assert_true(_world.tide.spend(_tom, _world))
	assert_eq(_tom.carrying, {"ore": 2})
	assert_eq(_world.stores.made["ore"], 2)
	assert_has(
		_world.chronicle.lines_since(-1, 9), "Tom found a lump of ore on the beach at low tide"
	)


func test_something_strange_stays_with_its_finder() -> void:
	_next_tide()
	_world.tide.finds.assign([{"who": "", "treasure": "a rusty key"}])
	_free(true)
	assert_true(_world.tide.spend(_tom, _world))
	assert_eq(_tom.treasures, ["a rusty key"])
	assert_eq(
		Messages.villager_detail(_world, "m", "tom")["villager"]["treasures"], ["a rusty key"]
	)
	var copy := Villager.new()
	copy.load_state(JSON.parse_string(JSON.stringify(_tom.save_state(), "", true, true)))
	assert_eq(copy.treasures, ["a rusty key"])


func test_nobody_goes_hungry_far_away_or_with_full_hands() -> void:
	_next_tide()
	_free()
	_tom.position = Vector2(50, -20)
	assert_false(_world.tide.spend(_tom, _world))
	_free()
	_tom.carrying["wood"] = 1
	assert_false(_world.tide.spend(_tom, _world))
	_tom.carrying.clear()
	_world.entities["food_store"].stock["food"] = 3
	assert_false(_world.tide.spend(_tom, _world))


func test_finds_are_saved_and_it_can_be_turned_off() -> void:
	_next_tide()
	var copy := Tide.new(_config)
	copy.load_rows(JSON.parse_string(JSON.stringify(_world.tide.save_rows())))
	assert_eq(copy.finds, _world.tide.finds)
	_config["tide"]["on"] = false
	_make_world()
	for i in 20 * DAY:
		_world._tick += 1
		_world.tide.step(_world)
	assert_eq(_world.tide.finds, [])
