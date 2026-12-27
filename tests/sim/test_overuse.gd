extends GutTest
## Places that grow back slower the emptier they are, and who leaves them alone (#318).

const Content := preload("res://content.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440

## How much each holds, and how much grows back in a day.
const SPOTS := {
	"nut_trees": [60.0, 10.0],
	"berry_bushes": [60.0, 10.0],
	"reed_bed": [120.0, 15.0],
	"forest_1": [600.0, 30.0],
}

var _config: Dictionary
var _world: World


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_world = _new_world()


func _new_world() -> World:
	var world := NewWorld.create(_config)
	assert_eq(NewWorld.populate(world), "")
	for id: String in SPOTS:
		var place: Place = world.entities[id]
		place.wild = ""  # with a spot and a stock of its own, as all of them were before #727
		place.resource.merge({"amount": SPOTS[id][0], "regrow_per_day": SPOTS[id][1]})
		place._set_left(SPOTS[id][0])
	return world


## Nobody is there to take anything.
func _midnights(count: int) -> void:
	for villager: Villager in _world.entities_of("villager"):
		_world.entities.erase(villager.id)
	for i in count:
		_world._tick += DAY - _world.calendar.minute_of_day(_world.tick)
		_world.overuse.step(_world)
		for place: Place in _world.entities_of("place"):
			place.step(_world)


func test_at_half_full_it_grows_back_as_ever_and_slower_below() -> void:
	var nuts: Place = _world.entities["nut_trees"]  # 60, and 10 a day
	for one: Array in [[40.0, 50.0], [30.0, 40.0], [15.0, 15.0 + 5.75], [0.0, 1.5]]:
		nuts._set_left(one[0])
		_midnights(1)
		assert_almost_eq(nuts.left, one[1], 0.001, "from %s" % one[0])


func test_an_empty_place_recovers_by_itself() -> void:
	for place: Place in _world.entities_of("place"):
		if "amount" in place.resource:
			place._set_left(0.0)
	_midnights(25)
	for id: String in ["nut_trees", "fishing_spot", "reed_bed"]:
		assert_gt(_world.entities[id].left, _world.entities[id].resource["amount"] * 0.5, id)


func test_stone_clay_and_ore_stay_as_they_were_and_so_does_everything_when_off() -> void:
	_world.entities["quarry_1"]._set_left(0.0)
	_midnights(1)
	assert_eq(_world.entities["quarry_1"].left, 2.0)
	_config["overuse"]["on"] = false
	_world = _new_world()
	_world.entities["nut_trees"]._set_left(0.0)
	_midnights(1)
	assert_eq(_world.entities["nut_trees"].left, 10.0)
	assert_eq(_lines(), [])


func test_gatherers_pass_over_places_that_run_low() -> void:
	var nuts: Place = _world.entities["nut_trees"]
	var berries: Place = _world.entities["berry_bushes"]
	nuts._set_left(5.0)
	assert_eq(_world.overuse.leave_alone([nuts, berries], _world), [berries])
	berries._set_left(5.0)
	assert_eq(_world.overuse.leave_alone([nuts, berries], _world), [], "there's enough to eat")
	_world.entities["food_store"].stock.erase("food")
	assert_eq(_world.overuse.leave_alone([nuts, berries], _world), [nuts, berries], "hungry")
	var forest: Place = _world.entities["forest_1"]
	forest._set_left(5.0)
	_world.cold.is_on = false
	assert_eq(_world.overuse.leave_alone([forest], _world), [], "building waits for the trees")
	_world.cold.is_on = true
	_world.cold._rules["below"] = 100  # degrees
	_world.entities["food_store"].stock["wood"] = 0
	assert_eq(_world.overuse.leave_alone([forest], _world), [forest], "nobody freezes for trees")
	_world.entities["food_store"].stock["wood"] = 100
	assert_eq(_world.overuse.leave_alone([forest], _world), [], "there's enough for a day")
	_world = _new_world()
	nuts = _world.entities["nut_trees"]
	berries = _world.entities["berry_bushes"]
	nuts._set_left(5.0)
	var tom: Villager = _world.entities["tom"]
	tom.position = nuts.position + Vector2(nuts.radius + 1.0, 0.0)
	var spot: Place = _world.routine.work._nearest_spot(
		"food", tom, _world, func(p: Place) -> bool: return p in [nuts, berries]
	)
	assert_eq(spot, berries)


func test_one_line_when_it_is_overused_and_one_when_it_recovered() -> void:
	_world.entities["nut_trees"]._set_left(1.0)
	_midnights(3)
	assert_eq(_lines(), ["Too much was taken from the nut trees"])
	_midnights(25)
	assert_eq(_lines(), ["Too much was taken from the nut trees", "The nut trees recovered"])


func _lines() -> Array:
	return _world.chronicle.lines_since(-1, 100)
