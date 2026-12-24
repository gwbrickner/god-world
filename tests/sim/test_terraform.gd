extends GutTest
## Raising and lowering land, and forests the god plants (#331).

const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Ground := preload("res://ground.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const Terraform := preload("res://terraform.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const FREE := {"x": 6.0, "z": -40.0}

var _config: Dictionary
var _world: World


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_config["weather"]["on"] = false
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")
	_world.ground.make(_world)


func _use(power: String, at := FREE) -> Dictionary:
	return _world.powers.use({"power": power, "at": at}, _world)


func _wait(minutes := 10) -> void:
	for i in minutes:
		_world.terraform.step(_world)


## The free land around a spot is flat and at this height, so that the numbers are easy.
func _flatten(height: int) -> void:
	for cell in Ground.cells_within(Vector2(FREE["x"], FREE["z"]), 14.0):
		_world.ground.heights[cell] = height
	for villager: Villager in _world.entities_of("villager"):
		villager.position = Vector2.ZERO


func _height() -> int:
	return _world.ground.height_at(Vector2(FREE["x"], FREE["z"]))


func test_a_hill_grows_in_ten_minutes_and_a_hollow_takes_it_away_again() -> void:
	_flatten(200)
	var before := _world.ground.heights.duplicate()
	assert_true(_use("raise_land")["done"])
	assert_eq(_height(), 200, "not at once")
	_wait(5)
	assert_between(_height(), 260, 280)
	_wait(5)
	assert_between(_height(), 330, 350, "the middle of a cell is a bit off the spot")
	_wait(5)
	assert_between(_height(), 330, 350, "it's done")
	assert_true(_use("lower_land")["done"])
	_wait()
	assert_eq(_world.ground.heights, before, "just as it was")


func test_there_is_a_highest_and_a_lowest() -> void:
	_flatten(500)
	for i in 4:
		_use("raise_land")
	_wait()
	assert_eq(_height(), 600, "also with several at once")
	_flatten(100)
	for i in 4:
		_use("lower_land")
	_wait()
	assert_eq(_height(), 50)
	assert_eq(_world.ground.is_water[Ground.cell_of(Vector2(6, -40))], 0, "no lake by accident")
	_flatten(50)
	assert_string_contains(_use("lower_land")["text"], "can't go any lower")


func test_nothing_moves_under_a_place_a_grave_or_a_person() -> void:
	_flatten(200)
	var tom: Villager = _world.entities["tom"]
	tom.position = Vector2(FREE["x"] + 4.0, FREE["z"])
	var buried := {"id": "old", "x": FREE["x"] - 5.0, "z": FREE["z"], "name": "Old"}
	_world.deaths.dead.append(buried)
	var well: Place = _world.entities["well"]
	var before := _world.ground.heights.duplicate()
	assert_true(_use("raise_land")["done"])
	assert_true(_use("raise_land", {"x": 9.0, "z": 0.0})["done"])
	_wait()
	var moved := 0
	for cell in Ground.COUNT:
		var spot := Ground.spot_of(cell)
		if before[cell] == _world.ground.heights[cell]:
			continue
		moved += 1
		assert_gt(spot.distance_to(tom.position), 2.0)
		assert_gt(spot.distance_to(Vector2(buried["x"], buried["z"])), 3.0)
		assert_gt(spot.distance_to(well.position), well.radius + 2.0)
	assert_gt(moved, 10)
	assert_false(
		_use("raise_land", {"x": 0.0, "z": 0.0})["done"] and before == _world.ground.heights
	)
	assert_eq(_use("raise_land", {"x": 118.0, "z": 118.0})["text"], "That's the sea.")


func test_a_field_on_raised_land_stays_dry() -> void:
	_flatten(60)
	assert_true(Ground.cell_of(Vector2(6, -40)) in _world.ground.low_cells(100, _world))
	_use("raise_land")
	_wait()
	assert_false(Ground.cell_of(Vector2(6, -40)) in _world.ground.low_cells(100, _world))


func test_his_forest_is_trees_that_people_can_fell() -> void:
	var forest: Place = _world.entities["forest_1"]
	var before := forest.left
	assert_true(_use("plant_forest")["done"])
	assert_gte(forest.left, before + 100.0, "about 200 logs, as far as there's room")
	assert_lte(forest.left, before + 220.0)
	assert_does_not_have(_world.entities, "forest_2")
	var near: Array[int] = _world.wilds.within(Vector2(FREE["x"], FREE["z"]), 15.0)
	assert_gt(near.size(), 10)
	for number in near:
		var spot: Vector2 = _world.wilds.spot_of(number)
		assert_false(_world.find_path(_world.spots_at("well")[0], spot).is_empty())
	assert_gt(_world.favor.help, 0.0, "it's a gift")
	_use("raise_land", {"x": -20.0, "z": -40.0})
	assert_almost_eq(_world.favor.help, 1.0, 0.01, "and a hill isn't")


func test_it_goes_on_after_a_save() -> void:
	_flatten(200)
	_use("raise_land")
	_wait(3)
	var copy := Terraform.new(_config)
	copy.load_state(JSON.parse_string(JSON.stringify(_world.terraform.save_state())))
	assert_eq_deep(copy.save_state(), _world.terraform.save_state())
	_world.terraform = copy
	_wait(7)
	assert_between(_height(), 330, 350)


func test_the_answer_says_when_hardly_anything_moved() -> void:
	_flatten(200)
	assert_eq(_use("raise_land")["text"].find("Only a little"), -1)
	var around := [Vector2(3, 0), Vector2(-3, 0), Vector2(0, 3), Vector2(0, -3)]
	for id: String in ["mira", "tom", "lise", "oskar"]:
		var spot: Vector2 = around.pop_back()
		_world.entities[id].position = spot + Vector2(FREE["x"], FREE["z"])
	assert_string_contains(_use("raise_land")["text"], "Only a little of the land could move")


func test_a_hill_stops_growing_under_a_new_building() -> void:
	_flatten(200)
	_use("raise_land")
	_wait(4)
	var spot := Vector2(FREE["x"], FREE["z"])
	var site: Place = Construction.begin("house", spot, _world)
	var flat := _height()
	_wait(10)
	for cell in Ground.cells_within(spot, site.radius):
		assert_eq(_world.ground.heights[cell], flat)
	assert_eq(_world.terraform.save_state()["growing"], [])


func test_no_forest_where_everybody_walks() -> void:
	_world.ground.trodden.fill(200)
	var trees: int = _world.wilds.things.size()
	assert_string_contains(_use("plant_forest")["text"], "no room")
	assert_eq(_world.wilds.things.size(), trees, "and not half of one")


func test_no_forest_grows_over_a_gift() -> void:
	_world.powers.gifts.append({"id": "gift_1", "x": 8.0, "z": -40.0, "item": "wood", "count": 5})
	_world.wilds.clear(Vector2(8, -40), 10.0)
	assert_true(_use("plant_forest")["done"])
	assert_eq(_world.wilds.within(Vector2(8, -40), 2.0), [] as Array[int])
	assert_gt(_world.wilds.within(Vector2(8, -40), 10.0).size(), 0, "only around it")
