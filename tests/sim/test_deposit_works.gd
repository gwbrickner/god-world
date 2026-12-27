extends GutTest
## Buildings on big deposits (#727): the quarry crane, the clay works and the mine.

const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const DepositWorks := preload("res://deposit_works.gd")
const Gathering := preload("res://gathering.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const VillageNeeds := preload("res://village_needs.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const CRANE := "quarry_crane"

var _world: World
var _quarry: Place


func before_each() -> void:
	var config := Content.load_object("config", "world")
	config["starting_stock"] = {"food_store": {"food": 300, "wood": 100, "stone": 60}}
	_world = NewWorld.create(config)
	assert_eq(NewWorld.populate(_world), "")
	_quarry = _world.entities["quarry_1"]


func _finish(id: String) -> void:
	var place: Place = _world.entities[id]
	place.finish(Construction.kind(place.building)["place"])


func test_each_goes_on_its_own_kind_of_deposit() -> void:
	var nodes := {}
	for kind: Dictionary in Construction.all_kinds():
		if "on_node" in kind:
			nodes[kind["id"]] = kind["on_node"]
	assert_eq(nodes, {CRANE: "stone", "clay_works": "clay", "mine": "ore"})
	for id: String in nodes:
		assert_not_null(DepositWorks.free_deposit(id, Vector2.ZERO, _world), id)


func test_nobody_builds_one_without_the_skill() -> void:
	var result := DepositWorks.build_here(CRANE, "quarry_1", _world)
	assert_false(result["done"])
	assert_eq(result["text"], "Nobody knows how to build that")
	assert_does_not_have(Construction.known(_world), CRANE)


func test_it_stands_on_the_deposit_and_people_still_dig_at_the_edge() -> void:
	_world.techs.known["masonry"] = 0
	var result := DepositWorks.build_here(CRANE, "quarry_1", _world)
	assert_true(result["done"], result["text"])
	assert_eq(result["text"], "They start on a quarry crane at the quarry")
	var crane: Place = _world.entities["quarry_crane_1"]
	assert_eq(crane.position, _quarry.position)
	assert_eq(crane.radius, _quarry.radius)
	assert_true(_quarry.has_some(), "the stone is still there")
	assert_eq(DepositWorks.build_here(CRANE, "quarry_1", _world)["done"], false, "one for each")
	assert_does_not_have(Construction.known(_world), CRANE, "and no other quarry to put one on")


func test_only_where_it_belongs() -> void:
	_world.techs.known["masonry"] = 0
	for place: String in ["clay_pit", "well", "nowhere"]:
		assert_false(DepositWorks.build_here(CRANE, place, _world)["done"], place)
	assert_false(DepositWorks.build_here("house", "quarry_1", _world)["done"])
	assert_false(DepositWorks.build_here("castle", "quarry_1", _world)["done"])


func test_a_typed_order_puts_it_there_too() -> void:
	_world.techs.known["masonry"] = 0
	var site := Construction.find_site(CRANE, _world.entities["well"], _world)
	assert_eq(site, _quarry.position)


func test_people_dig_three_times_as_fast_when_it_stands() -> void:
	_world.techs.known["masonry"] = 0
	var tom: Villager = _world.entities["tom"]
	var minutes := func() -> int:
		var task := {}
		Gathering.work_a_minute(tom, task, _quarry, 1.0, _world)
		return task["work_until"] - _world.tick
	var by_hand: int = minutes.call()
	DepositWorks.build_here(CRANE, "quarry_1", _world)
	assert_eq(minutes.call(), by_hand, "not while it's going up")
	_finish("quarry_crane_1")
	assert_almost_eq(minutes.call() * 3, by_hand, 3)


func test_they_ask_for_one_when_they_lack_stone() -> void:
	_world.techs.known["masonry"] = 0
	assert_eq(VillageNeeds.find([CRANE], _world), [], "60 stone is enough")
	_world.entities["food_store"].stock["stone"] = 4
	var needs := VillageNeeds.find([CRANE], _world)
	assert_eq(needs.size(), 1)
	var line := "There's little stone (4), and at the quarry they get it out by hand"
	assert_eq(needs[0]["line"], line)
	assert_false(_world.self_build.is_theirs(CRANE, _world), "they ask, and don't start it")
