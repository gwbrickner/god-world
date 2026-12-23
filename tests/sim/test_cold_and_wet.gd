extends GutTest
## Mud, floods and cold winters (#345).

const Content := preload("res://content.gd")
const Light := preload("res://light.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const VillageNeeds := preload("res://village_needs.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const WINTER_DAY := 33

var _config: Dictionary
var _world: World
var _tom: Villager
var _house: Place


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_config["births"]["max_villagers"] = 0
	_make_world()


func _make_world() -> void:
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")
	_tom = _world.entities["tom"]
	_house = _world.entities[_tom.house]


func _give(item: String, count: int) -> void:
	_world.stores._change(_world.entities["food_store"].stock, item, count)


func _put(kind: String, hours: int) -> void:
	var spell := {"kind": kind, "until": _world.tick + hours * 60, "cause": "nature"}
	_world.weather._spells.assign([spell])


## An hour of the clock, without anyone moving.
func _hour(what: Array) -> void:
	_world._tick += 60 - _world.tick % 60
	for system: String in what:
		_world.get(system).step(_world)


func test_mud_slows_whoever_leaves_the_trodden_ways() -> void:
	var path := PackedVector2Array([Vector2(20, 0)])
	assert_eq(_world.ground.footing(Vector2.ZERO, path), 1.0)
	_put("rain", 99)
	for i in 12:
		_hour(["ground"])
	assert_eq(_world.ground.wet, 1.0)
	assert_almost_eq(_world.ground.footing(Vector2.ZERO, path), 0.6, 0.001)
	for i in 14:
		_world.ground.tread(Vector2.ZERO, path)
	assert_eq(_world.ground.footing(Vector2.ZERO, path), 1.0, "a real path by now")
	_put("clear", 99)
	for i in 40:
		_hour(["ground"])
	assert_eq(_world.ground.wet, 0.0, "it dried")


func test_long_rain_floods_low_ground_and_the_silt_helps_next_year() -> void:
	var fields := []
	for at: Vector2 in [Vector2(30, -30), Vector2(-30, -30)]:
		var field: Place = _world.spawn("place", "field_%d" % (fields.size() + 1))
		var about := {"label": "field", "x": at.x, "z": at.y, "radius": 3, "provides": []}
		field.setup(about)
		field.finish({"provides": [], "grows": "food"})
		field.crop.merge({"state": "ripe", "left": 100}, true)
		fields.append(field)
	for cell in _world.ground.COUNT:
		if not _world.ground.is_water[cell]:
			_world.ground.heights[cell] = 50 if _world.ground.spot_of(cell).x > 25.0 else 300
	_put("rain", 99)
	for i in 14:
		_hour(["floods"])
	assert_eq([fields[0].crop["left"], fields[1].crop["left"]], [60, 100])
	assert_eq([fields[0].silt_year, fields[1].silt_year], [2, 0])
	var under: int = _world.floods.cells[0]
	assert_eq(_world.ground.is_water[under], 1)
	assert_string_ends_with(_world.chronicle.lines_since(-1, 9)[-1], "and with it 1 field")
	_put("clear", 99)
	for i in 49:
		_hour(["floods"])
	assert_eq(_world.floods.cells, [])
	assert_eq(_world.ground.is_water[under], 0)


func test_a_fire_keeps_them_warm_and_burns_wood() -> void:
	_world._tick = WINTER_DAY * DAY
	_put("snow", 99)
	assert_true(_world.cold.is_cold(_world))
	_give("wood", 10)
	_tom.set_need("warmth", 40)
	for i in 4:
		_hour(["cold"])
	assert_true(_world.light.is_hearth_lit(_house, _world))
	assert_eq(_tom.needs["warmth"], 100.0)
	var homes := Light.homes(_world).size()
	assert_eq(_world.stores.used["wood"], 2 * homes, "one piece every four hours in each house")
	_tom.place = "forest_1"
	var before: float = _tom.needs["warmth"]
	_hour(["cold"])
	assert_lt(_tom.needs["warmth"], before)


func test_without_wood_it_stays_cold_and_that_is_told_once() -> void:
	_world._tick = WINTER_DAY * DAY
	_put("snow", 99)
	_tom.set_need("warmth", 40)
	for i in 5:
		_hour(["cold"])
	assert_lt(_tom.needs["warmth"], 40.0)
	assert_false(_world.light.is_hearth_lit(_house, _world))
	var lines: Array = _world.chronicle.lines_since(-1, 99)
	assert_eq(lines.count("There's no wood left for a fire in the holt house"), 1)
	assert_false(_world.cold.goes_home(_tom, _world), "it's no warmer there")


func test_who_is_too_cold_goes_home_until_they_are_warm() -> void:
	_world._tick = WINTER_DAY * DAY
	_put("snow", 99)
	_give("wood", 10)
	_tom.set_need("warmth", 20)
	assert_true(_world.cold.goes_home(_tom, _world))
	_tom.set_need("warmth", 50)
	assert_true(_world.cold.goes_home(_tom, _world), "not yet")
	_tom.set_need("warmth", 65)
	assert_false(_world.cold.goes_home(_tom, _world))


func test_cold_makes_tired_and_sick_the_weak_most() -> void:
	var cold: RefCounted = _world.cold
	assert_eq(cold.sick_factor(_tom, _world), 1.0)
	_tom.set_need("warmth", 10)
	assert_eq(cold.sick_factor(_tom, _world), 2.0)
	var hanne: Villager = _world.entities["hanne"]
	hanne.set_need("warmth", 10)
	assert_eq(cold.sick_factor(hanne, _world), 3.0)
	_tom.hours_cold = 5
	_world.tiredness._add_up(_tom, _world)
	assert_almost_eq(_tom.tiredness, 0.1, 0.001)
	assert_eq(_tom.hours_cold, 0)


func test_the_village_wants_firewood_before_winter() -> void:
	var usual: float = _world.stores.target("wood", _world)
	assert_eq(_world.cold.needs_line(_world), "")
	_world._tick = 27 * DAY
	var homes := Light.homes(_world).size()
	assert_eq(_world.stores.target("wood", _world), usual + 60.0 * homes)
	assert_string_starts_with(_world.cold.needs_line(_world), "There isn't enough firewood")
	_world._tick = 35 * DAY
	assert_lt(_world.stores.target("wood", _world), usual + 40.0 * homes)
	_give("wood", 1000)
	assert_eq(_world.cold.needs_line(_world), "")


func test_a_village_with_wood_gets_through_the_winter() -> void:
	_give("wood", 600)
	_give("food", 3000)
	_world._tick = 29 * DAY
	var coldest := 100.0
	for i in 11 * DAY:
		_world.step()
		for villager: Villager in _world.entities_of("villager"):
			coldest = minf(coldest, villager.needs["warmth"])
	assert_eq(_world.entities_of("villager").size(), 8)
	assert_gt(coldest, 0.0)
	assert_lt(coldest, 95.0, "but it was cold")


func test_each_can_be_turned_off_and_all_of_it_is_saved() -> void:
	_world.ground.wet = 0.5
	_world.floods.cells.assign([1800])
	_world.floods._rained.assign([true, false, true])
	_tom.is_warming = true
	_tom.footing = 0.75
	var saved: Dictionary = JSON.parse_string(
		JSON.stringify(
			{"f": _world.floods.save_state(), "t": _tom.save_state(), "h": _house.save_state()}
		)
	)
	var old := _world.floods.save_state()
	_world.floods.load_state(saved["f"])
	assert_eq(_world.floods.save_state(), old)
	_world.floods.load_state({})
	assert_eq(_world.floods.save_state(), {"cells": [], "until": 0, "rained": ""})
	assert_eq([saved["t"]["footing"], saved["t"]["is_warming"]], [0.75, true])
	for part: String in ["mud", "flood", "cold"]:
		_config[part]["on"] = false
	_make_world()
	_world._tick = WINTER_DAY * DAY
	_put("rain", 99)
	for i in 20:
		_hour(["ground", "floods", "cold"])
	assert_eq(_world.ground.wet, 0.0)
	assert_eq(_world.floods.cells, [])
	assert_false(_world.cold.is_cold(_world))
	assert_eq(VillageNeeds.lines([], _world), [])
