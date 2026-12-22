extends GutTest
## Groundwater, wells and fetching water (#350).

const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const Speed := preload("res://speed.gd")
const Villager := preload("res://villager.gd")
const Water := preload("res://water.gd")
const World := preload("res://world.gd")

const DAY := 1440

var _config: Dictionary
var _world: World
var _water: Water


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_config["water"]["near"] = 5  # so that someone has to walk
	_make_world()


func _make_world() -> void:
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")
	_water = _world.water


func _put(kind: String, hours: int) -> void:
	var spell := {"kind": kind, "until": _world.tick + hours * 60, "cause": "nature"}
	_world.weather._spells.assign([spell])


## Only the water, minute by minute.
func _let_pass(minutes: int) -> void:
	for i in minutes:
		_world._tick += 1
		_water.step(_world)


func test_rain_fills_the_ground_and_use_empties_it() -> void:
	_put("rain", 99)
	_let_pass(5 * 60)
	assert_almost_eq(_water.level, 0.8, 0.001)
	_put("clear", 99999)
	_let_pass(DAY)
	assert_almost_eq(_water.level, 0.8 - 8 * 0.002 - 0.012, 0.001)
	assert_false(_water.is_low)


func test_wells_run_low_and_fill_again_and_that_is_told_once() -> void:
	_water.level = 0.26
	_put("clear", 99999)
	_let_pass(3 * DAY)
	assert_true(_water.is_low)
	assert_eq(_water.source_for(Vector2.ZERO, _world).id, Water.SPRING)
	_put("rain", 999)
	_let_pass(12 * 60)
	assert_false(_water.is_low)
	assert_eq(_water.source_for(Vector2.ZERO, _world).id, "well")
	var lines: Array = _world.chronicle.lines_since(-1, 99).filter(
		func(line: String) -> bool: return "well" in line
	)
	assert_eq(lines.size(), 2)


func test_one_adult_of_each_home_fetches_water() -> void:
	_world._tick = 10 * 60 - 1
	_let_pass(1)
	assert_eq(_water.fetching.size(), 3)
	for house: String in _water.fetching:
		var villager: Villager = _world.entities[_water.fetching[house]]
		assert_eq(villager.house, house)
		assert_ne(villager.id, "elsie")
		assert_true(_water.spend(villager, _world))
		villager.place = "well"
		villager._path.clear()
	_let_pass(1)
	assert_eq(_water.fetching.values(), ["", "", ""])
	assert_false(_water.spend(_world.entities["tom"], _world))


func test_a_home_without_water_works_slower_the_next_day() -> void:
	_world._tick = 10 * 60 - 1
	_let_pass(8 * 60 + 1)  # until midnight, and nobody went
	var tom: Villager = _world.entities["tom"]
	assert_eq(_water.pace_of(tom, _world), 0.9)
	_world._tick += DAY
	assert_eq(_water.pace_of(tom, _world), 1.0)


func test_with_a_well_close_by_nobody_has_to_walk() -> void:
	_config["water"]["near"] = 60
	_make_world()
	_world._tick = 10 * 60 - 1
	_let_pass(8 * 60 + 1)
	assert_eq(_water.pace_of(_world.entities["tom"], _world), 1.0)


func test_they_really_go_in_a_normal_day() -> void:
	for i in 2 * DAY:
		_world.step()
	for villager: Villager in _world.entities_of("villager"):
		assert_eq(_water.pace_of(villager, _world), 1.0, villager.name)


func test_another_well_for_many_people_or_a_far_home() -> void:
	assert_false(_water.wants_well(_world))
	_config["water"]["people_per_well"] = 4
	_make_world()
	assert_false(_water.wants_well(_world), "they don't know how")
	_world.techs.known["wells"] = 1
	assert_true(_water.wants_well(_world))
	_world.stores._change(_world.entities["food_store"].stock, "stone", 100)
	_world.stores._change(_world.entities["food_store"].stock, "wood", 100)
	_world.self_build._start_one(_world)
	var well: Place = _world.entities["dug_well_1"]
	assert_false(_water.wants_well(_world), "it's going up")
	assert_eq(Water.wells(_world).size(), 1)
	well.finish(Construction.kind("dug_well")["place"])
	assert_eq(Water.wells(_world).size(), 2)


func test_no_well_for_a_far_home_that_it_would_not_help() -> void:
	_world.techs.known["wells"] = 1
	var home: Place = _world.entities["holt_house"]
	home.position = Vector2(48, 0)
	assert_true(_water.wants_well(_world), "there's room, and it's far")
	assert_eq(_water.where_next(_world), home)
	for i in 40:  # everything around it is taken
		var rock: Place = _world.spawn("place", "rock_%d" % i)
		rock.position = home.position + Vector2.from_angle(i * 2.4) * (4.0 + i * 0.9)
		rock.radius = 5.0
	assert_false(_water.wants_well(_world))
	for i in 5:
		_world.stores._change(_world.entities["food_store"].stock, "stone", 100)
		_world.stores._change(_world.entities["food_store"].stock, "wood", 100)
		_world.self_build._start_one(_world)
		for site: Place in Construction.sites(_world):
			site.finish(Construction.kind(site.building)["place"])
	assert_eq(Water.wells(_world).size(), 1)


func test_whoever_is_late_gives_up() -> void:
	_world._tick = 10 * 60 - 1
	_let_pass(1)
	var house: String = _water.fetching.keys()[0]
	var villager: Villager = _world.entities[_water.fetching[house]]
	assert_true(_water.spend(villager, _world))
	_let_pass(5 * 60)
	assert_eq(_world.calendar.minute_of_day(_world.tick), Water.FETCH_UNTIL)
	assert_false(_water.spend(villager, _world))


func test_it_is_saved_shown_and_can_be_turned_off() -> void:
	_water.level = 0.2
	_let_pass(DAY)
	var copy := Water.new(_config)
	copy.load_state(JSON.parse_string(JSON.stringify(_water.save_state(), "", true, true)))
	assert_eq(copy.save_state(), _water.save_state())
	copy.load_state({})
	assert_eq([copy.level, copy.is_low], [0.7, false])
	var speed := Speed.new(_config["seconds_per_tick"])
	assert_true(Messages.snapshot(_world, speed)["water"]["low"])
	_config["water"]["on"] = false
	_make_world()
	_let_pass(DAY)
	assert_eq(_water.level, 0.7)
	assert_does_not_have(Messages.snapshot(_world, speed), "water")
