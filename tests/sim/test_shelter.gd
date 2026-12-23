extends GutTest
## The first days on the beach (#385).

const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Households := preload("res://households.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const SaveStore := preload("res://save_store.gd")
const Shelter := preload("res://shelter.gd")
const VillageNeeds := preload("res://village_needs.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DIR := "user://gut_beach_saves"

var _world: World
var _wreck: Place


func before_each() -> void:
	_world = _new_world()
	assert_eq(NewWorld.populate(_world, Content.default_dir(), "shipwreck"), "")
	_wreck = Shelter.of(_world)


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func _new_world() -> World:
	return NewWorld.create(Content.load_object("config", "world"))


func _build(id: String) -> Place:
	var site := Construction.begin(id, Construction.find_site(id, null, _world), _world)
	site.finish(Construction.kind(id)["place"])
	return site


func _living_in(id: String) -> int:
	return (
		_world
		. entities_of("villager")
		. filter(func(villager: Villager) -> bool: return villager.house == id)
		. size()
	)


func _hour() -> void:
	_world._tick = (_world.tick / 60 + 1) * 60
	Shelter.step(_world)


func test_everyone_sleeps_in_the_wreck_and_everything_is_in_it() -> void:
	assert_eq(_wreck.id, "wreck")
	assert_eq(_living_in("wreck"), 8)
	assert_eq(_wreck.stock["food"], 240)
	assert_eq(_world.entities["well"].label, "The campfire")
	for id: String in ["food_store", "holt_house", "fenn_house", "reed_house"]:
		assert_does_not_have(_world.entities, id)
	assert_eq(_world.births.free_beds(_wreck, _world), 0, "no children under a sail")


func test_the_app_hears_that_the_well_looks_like_a_campfire() -> void:
	var village := _new_world()
	assert_eq(NewWorld.populate(village), "")
	for case: Array in [[_world, "campfire"], [village, null]]:
		for place: Dictionary in Messages.world_static(case[0])["places"]:
			var expected: Variant = case[1] if place["id"] == "well" else null
			assert_eq(place.get("looks_like"), expected, place["id"])


func test_a_night_there_gives_back_less() -> void:
	var tom: Villager = _world.entities["tom"]
	assert_almost_eq(Shelter.rest_share(tom, _world), 0.6, 0.0001)
	tom.place = _build("house").id
	assert_eq(Shelter.rest_share(tom, _world), 1.0)


func test_families_move_out_one_by_one_and_then_the_ship_is_wood() -> void:
	_build("house")
	_hour()
	assert_eq(_living_in("wreck"), 5, "a house has four beds, and the biggest family has three")
	_build("house")
	_hour()
	_build("house")
	_hour()
	assert_eq(_living_in("wreck"), 0)
	assert_eq(Shelter.of(_world), _wreck, "not before there's a store")
	var before: Dictionary = _world.stores.totals(_world).duplicate()
	var store := _build("storehouse")
	_hour()
	assert_null(Shelter.of(_world))
	assert_does_not_have(_world.entities, "wreck")
	assert_eq(store.stock["food"], before["food"], "nothing is lost")
	assert_eq(store.stock["wood"], before["wood"] + 60)
	assert_eq(_world.chronicle.history[-1]["text"], "They took the ship apart. Nobody is leaving")


func test_the_ship_does_not_come_back_after_a_restart() -> void:
	for i in 3:
		_build("house")
	_build("storehouse")
	_hour()
	assert_does_not_have(_world.entities, "wreck")
	var store := SaveStore.new(DIR)
	assert_true(store.write(_world), store.error)
	var again := _new_world()
	assert_eq(again.restore(store.read(store.find_saves()[0])), "")
	assert_eq(NewWorld.add_new_places(again), "")
	assert_does_not_have(again.entities, "wreck")
	assert_eq(again.entities["landing"].save_state(), _world.entities["landing"].save_state())
	assert_eq(again.stores.totals(again), _world.stores.totals(_world))


func _take_the_ship_apart() -> Place:
	for i in 3:
		_build("house")
	_build("storehouse")
	_hour()
	return _world.entities.get("landing")


func test_the_beach_stays_as_a_place_without_a_use() -> void:
	assert_does_not_have(_world.entities, "landing", "not while the ship is there")
	var landing := _take_the_ship_apart()
	assert_eq(landing.label, "The landing")
	assert_eq(landing.position, _wreck.position)
	assert_eq(landing.provides, [] as Array[String])
	assert_false(landing.is_store)
	for place: Dictionary in Messages.world_static(_world)["places"]:
		if place["id"] == "landing":
			assert_eq(place["looks_like"], "landing")
			assert_eq(place["radius"], _wreck.radius)


func test_people_walk_across_the_landing_but_nobody_builds_there() -> void:
	var landing := _take_the_ship_apart()
	var beside := Vector2(1.0, 0.0)
	assert_true(_world.can_stand_on(landing.position + beside))
	assert_true(
		_world.is_clear(landing.position + Vector2(1, -3), landing.position + Vector2(1, 3))
	)
	assert_false(Construction._fits(landing.position + beside * 3.0, 1.0, _world))
	assert_eq(_world.spots_at("landing").size(), 16, "somebody may still go there")


func test_the_ground_there_never_changes() -> void:
	var cell: int = _world.ground.cell_of(_wreck.position)
	var before: int = _world.ground.heights[cell]
	_take_the_ship_apart()
	assert_eq(_world.ground.heights[cell], before)


func test_a_world_whose_ship_went_before_gets_its_beach_back() -> void:
	_take_the_ship_apart()
	_world.remove_place(_world.entities["landing"])
	assert_eq(NewWorld.add_new_places(_world), "")
	assert_eq(_world.entities["landing"].position, _wreck.position)
	assert_eq(_world.entities["landing"].room(), _wreck.radius)


func test_nobody_moves_back_into_the_wreck() -> void:
	var house := _build("house")
	var tom: Villager = _world.entities["tom"]
	var mira: Villager = _world.entities["mira"]
	for id: String in ["tom", "mira", "elsie", "ana"]:
		_world.entities[id].house = house.id
	assert_eq(_world.births.free_beds(_wreck, _world), 0, "though four beds are empty")
	Households._make_room(tom, mira, _world)
	assert_eq(tom.house, house.id, "a full house is still better than a sail")
	assert_does_not_have(Households.houses(_world), _wreck)


func test_a_home_comes_before_a_third_field() -> void:
	assert_string_contains(VillageNeeds._short_of_homes(_world), "nobody has a house")
	assert_ne(VillageNeeds._short_of_food("field", _world), "")
	_build("field")
	_build("field")
	assert_eq(VillageNeeds._short_of_food("field", _world), "")


func test_nobody_digs_a_field_too_late_while_food_is_short() -> void:
	var day: int = _world.calendar.MINUTES_PER_DAY
	var is_asked := func(on_day: int, food: int) -> bool:
		_world._tick = (on_day - 1) * day + 600
		_wreck.stock["food"] = food
		return not VillageNeeds._short_of_food("field", _world).is_empty()
	assert_true(is_asked.call(2, 60), "in spring it can still be planted")
	assert_false(is_asked.call(9, 60), "it wouldn't be ready before summer")
	assert_false(is_asked.call(15, 60), "they bring food instead")
	assert_false(is_asked.call(25, 60), "in autumn too")
	assert_true(is_asked.call(35, 60), "in winter they dig for the spring")
	var plenty := ceili(60 * 10.5 / _world.farming.days_of_food(_world))
	assert_gt(plenty, 60)
	assert_true(is_asked.call(15, plenty), "with enough in store they can dig early")


func test_a_workshop_waits_until_everybody_has_a_home() -> void:
	_build("storehouse")
	_build("field")
	_build("field")
	var wants := func() -> Array:
		return VillageNeeds.find(Construction.known(_world), _world).map(
			func(need: Dictionary) -> String: return need["building"]
		)
	assert_eq(wants.call(), ["house"])
	for i in 3:
		_build("house")
	_hour()
	assert_has(wants.call(), "workshop")


func test_a_waterhole_once_and_only_after_a_shipwreck() -> void:
	assert_true(_world.water.wants_waterhole(_world))
	assert_eq(_world.water.source_for(Vector2.ZERO, _world).id, "fishing_spot", "the spring")
	assert_has(Construction.known(_world), "waterhole")
	var hole := _build("waterhole")
	assert_eq(_world.water.source_for(Vector2.ZERO, _world), hole)
	assert_false(_world.water.wants_waterhole(_world))
	assert_does_not_have(Construction.known(_world), "waterhole")
	var village := _new_world()
	assert_eq(NewWorld.populate(village), "")
	assert_does_not_have(Construction.known(village), "waterhole")
	assert_false(village.water.wants_waterhole(village))


func test_a_restart_brings_no_houses_and_keeps_the_wreck() -> void:
	var store := SaveStore.new(DIR)
	assert_true(store.write(_world), store.error)
	var again := _new_world()
	assert_eq(again.restore(store.read(store.find_saves()[0])), "")
	assert_eq(NewWorld.add_new_places(again), "")
	assert_does_not_have(again.entities, "food_store")
	assert_eq(Shelter.of(again).shelter, _wreck.shelter)
	assert_eq(again.entities["well"].label, "The campfire")
