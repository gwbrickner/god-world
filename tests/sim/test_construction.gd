extends GutTest
## Building orders, sites, builders and what a finished building is (decisions 0028
## and 0031).

const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const OrderReport := preload("res://order_report.gd")
const Orders := preload("res://orders.gd")
const Place := preload("res://place.gd")
const SaveStore := preload("res://save_store.gd")
const Speed := preload("res://speed.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const DIR := "user://gut_construction_saves"
const PLENTY := {"food": 300, "wood": 100, "stone": 60, "clay": 30, "fibre": 30}

var _world: World
var _orders: Orders


func before_each() -> void:
	_orders = Orders.new()
	_world = _new_world(PLENTY)


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func _config(stock: Dictionary) -> Dictionary:
	var config := Content.load_object("config", "world")
	config["starting_stock"] = {"food_store": stock}
	return config


func _new_world(stock: Dictionary) -> World:
	var world := NewWorld.create(_config(stock))
	assert_eq(NewWorld.populate(world), "")
	return world


func _order(building: Variant, near: Variant = null, who := []) -> Dictionary:
	var scope := {"all": true} if who.is_empty() else {"villagers": who}
	return {"scope": scope, "action": "build", "target": building, "near": near}


func _build(building: String, near: Variant = null, who := []) -> Place:
	assert_eq(_orders.hand_out(_order(building, near, who), _world), "")
	return _world.entities["%s_1" % building]


func _villager(id: String) -> Villager:
	return _world.entities[id]


func _step_until(done: Callable, most := 5 * DAY) -> void:
	for i in most:
		if done.call():
			return
		_world.step()
	fail_test("never happened")


func test_the_menu_has_the_numbers_graeson_confirms() -> void:
	var entry := {}
	for option: Dictionary in _orders.menu(_world):
		if option["id"] == "build":
			entry = option
	var details := {}
	for target: Dictionary in entry["targets"]:
		details[target["id"]] = target["detail"]
	assert_eq(details["storehouse"], "2 builders, 30 wood, 10 stone, about 1 work day")
	assert_eq(details["drying_rack"], "2 builders, 10 wood, 10 fibre, about 2 work hours")
	assert_does_not_have(details, "bakery", "it needs a tech")
	assert_has(entry["near"], {"id": "forest_1", "label": "The forest"})


func test_the_square_around_the_well_stays_free() -> void:
	var square: float = _world.self_build.square
	assert_gt(square, 0.0)
	for near: Variant in ["well", null, "holt_house", "food_store"]:
		for id: String in ["house", "field", "storehouse"]:
			var place: Place = null if near == null else _world.entities[near]
			var spot := Construction.find_site(id, place, _world)
			var kept := spot.length() - Construction._radius(Construction.kind(id))
			assert_gte(kept, square - 0.02, "%s near %s" % [id, near])
			Construction.begin(id, spot, _world)
	assert_has(_world.entities, "holt_house", "what stood there stays")
	_world.self_build.square = 0.0
	assert_lt(Construction.find_site("monument", _world.entities["well"], _world).length(), square)


func test_a_site_is_near_the_place_and_everything_stays_reachable() -> void:
	for near: Variant in ["forest_1", "well", "fishing_spot", "quarry_1", "holt_house", null]:
		_world = _new_world(PLENTY)
		for i in 3:
			assert_eq(_orders.hand_out(_order("house", near), _world), "")
			var site: Place = _world.entities["house_%d" % (i + 1)]
			if near != null and i == 0:
				var place: Place = _world.entities[near]
				var between := (
					site.position.distance_to(place.position) - site.radius - place.radius
				)
				assert_between(between, 2.0 - 0.001, 26.0, near)
			assert_lt(site.position.length() + site.radius, _world.island_radius)
		var from: Vector2 = _world.spots_at("well")[0]
		for place: Place in _world.entities_of("place"):
			for spot in _world.spots_at(place.id):
				if _world.find_path(from, spot).is_empty():
					fail_test("can't get to %s with houses near %s" % [place.id, near])
					return


func test_with_no_room_nothing_is_built() -> void:
	var refused := ""
	for i in 60:
		refused = _orders.hand_out(_order("house", "well"), _world)
		if not refused.is_empty():
			break
	assert_eq(refused, "there's no room for a house near the well")


func test_whoever_stands_there_or_walks_through_makes_way() -> void:
	var spot := Construction.find_site("house", _world.entities["well"], _world)
	var tom := _villager("tom")
	tom.place = ""
	tom.position = spot
	var ana := _villager("ana")
	assert_eq(
		_orders.hand_out(
			{"scope": {"villagers": ["ana"]}, "action": "go_to", "target": "holt_house"}, _world
		),
		""
	)
	var site := Construction.begin("house", spot, _world)
	assert_gt(tom.position.distance_to(site.position), site.radius)
	while ana.is_walking():
		_world.step()
		assert_gt(ana.position.distance_to(site.position), site.radius)
	assert_eq(ana.place, "holt_house")


func test_builders_fetch_and_build_until_it_is_a_place() -> void:
	var site := _build("storehouse", "food_store", ["tom", "ana"])
	assert_eq([_villager("tom").order["id"], _villager("ana").order["id"]], ["build", "build"])
	assert_false(site.is_store)
	var seen := {}
	var stages := {}
	while not site.is_built() and _world.tick < 5 * DAY:
		_world.step()
		seen[Messages.activity_text(_villager("tom"), _world)] = true
		if not site.is_built():
			stages[Construction.describe(site, _world)["stage_label"]] = true
	assert_true(site.is_built())
	assert_true(site.is_store)
	assert_eq(stages.keys(), ["foundation", "walls", "roof"])
	assert_has(seen, "fetching wood from the food store (ordered)")
	assert_has(seen, "carrying 4 logs to the storehouse (ordered)")
	assert_has(seen, "building the storehouse (ordered)")
	var burned := 0  # a cold spring night can cost some wood too (#345)
	for place: Place in _world.entities_of("place"):
		burned += int(place.fire_until > 0)
	assert_between(_world.stores.used["wood"], 30, 30 + 3 * burned)
	assert_eq(_world.stores.used["stone"], 10)


func test_no_more_goes_up_than_there_is_material_for() -> void:
	_world = _new_world({"food": 300, "wood": 15, "stone": 60})
	for place: Place in _world.entities_of("place"):
		if place.resource.get("item") == "wood":
			place.resource = {}
	_world.wilds.clear(Vector2.ZERO, 120.0)  # no wood on the plot either
	var site := _build("storehouse")
	for i in 3 * DAY:
		_world.step()
	assert_almost_eq(Construction.progress(site), 0.5, 0.001)
	assert_eq(Construction.missing(site), {"wood": 15})
	assert_eq(Construction.builders_of(site, _world), [], "they do something else meanwhile")


func test_missing_material_gets_gathered() -> void:
	_world = _new_world({"food": 300})
	var site := _build("storehouse")
	_step_until(site.is_built, 8 * DAY)


func test_never_more_builders_than_fit_and_builders_by_job_come_first() -> void:
	_villager("oskar").job = "builder"
	_villager("oskar").has_fixed_job = true
	var site := _build("storehouse", "well")
	var builders := Construction.builders_of(site, _world)
	assert_eq(builders.size(), 2)
	assert_has(builders, _villager("oskar"))
	for i in 2 * DAY:
		_world.step()
		if site.is_built():
			break
		assert_lt(Construction.builders_of(site, _world).size(), 3)


func test_a_second_building_gets_its_own_builders() -> void:
	var first := _build("storehouse")
	var second := _build("workshop")
	assert_eq(Construction.builders_of(first, _world).size(), 2)
	assert_eq(Construction.builders_of(second, _world).size(), 2)


func test_the_morning_rule_finds_builders() -> void:
	var spot := Construction.find_site("house", null, _world)
	Construction.begin("house", spot, _world)
	_world.step()
	var builders := _world.entities_of("villager").filter(
		func(villager: Villager) -> bool: return villager.job == "builder"
	)
	assert_eq(builders.size(), 3)


func test_an_urgent_need_ends_the_order_and_they_go_on_at_work() -> void:
	var site := _build("house", "well", ["tom"])
	var tom := _villager("tom")
	for i in 60:
		_world.step()
	tom.set_need("hunger", 5.0)
	_step_until(func() -> bool: return tom.order.is_empty(), 60)
	assert_eq(tom.job, "builder")
	_step_until(func() -> bool: return tom.task.get("target") == site.id, DAY)


func test_who_and_what_an_order_can_be_about() -> void:
	assert_string_contains(_orders.hand_out(_order("bakery"), _world), "nobody knows")
	assert_string_contains(_orders.hand_out(_order("castle"), _world), "nobody knows")
	assert_string_contains(_orders.hand_out(_order(null), _world), "nobody knows")
	assert_string_contains(_orders.hand_out(_order("house", "moon"), _world), "no such place")
	assert_string_contains(
		_orders.hand_out(_order("house", null, ["elsie"]), _world), "only adults work"
	)
	assert_eq(Construction.sites(_world), [])


func test_a_site_is_no_place_to_send_anyone_yet() -> void:
	var site := _build("house")
	for option: Dictionary in _orders.menu(_world):
		if option["id"] == "cancel_building":
			continue
		for list: String in ["targets", "near"]:
			for target: Dictionary in option.get(list, []):
				assert_ne(target["id"], site.id)
	assert_string_contains(
		_orders.hand_out({"scope": {"all": true}, "action": "go_to", "target": site.id}, _world),
		"needs a place"
	)


func test_a_site_of_any_kind_is_the_same_after_a_save() -> void:
	for id: String in Construction.known(_world):
		var site := _build(id)
		var before := site.save_state().duplicate(true)
		site.load_state(JSON.parse_string(JSON.stringify(before, "", true, true)))
		assert_eq(site.save_state(), before, id)


func test_a_house_and_a_drying_rack_do_what_they_are_for() -> void:
	var house := _build("house")
	var rack := _build("drying_rack")
	_step_until(func() -> bool: return house.is_built() and rack.is_built(), 8 * DAY)
	assert_eq(house.provides, ["sleep"] as Array[String])
	assert_almost_eq(rack.spoil_factor, 0.2, 0.0001)
	assert_eq(_orders.hand_out(_order("house"), _world), "")
	assert_eq(_world.entities["house_2"].label, "house 2")


func test_clients_see_the_site_and_then_the_place() -> void:
	var speed := Speed.new({"idle": 15, "normal": 5, "fast": 0.8})
	assert_does_not_have(Messages.snapshot(_world, speed), "projects")
	var site := _build("storehouse", "well", ["tom"])
	var project: Dictionary = Messages.snapshot(_world, speed)["projects"][0]
	assert_eq([project["id"], project["building"]], ["storehouse_1", "storehouse"])
	assert_eq([project["w"], project["d"]], [5.0, 4.0])
	assert_eq([project["stage"], project["stage_label"]], [0, "foundation"])
	assert_eq(project["missing"], {"wood": 30, "stone": 10})
	assert_eq(project["builders"], ["tom"])
	assert_eq(_place_message(site.id), {})
	_step_until(site.is_built)
	assert_does_not_have(Messages.snapshot(_world, speed), "projects")
	assert_eq(_place_message(site.id)["building"], "storehouse")
	assert_eq(_place_message(site.id)["w"], 5.0)


func _place_message(id: String) -> Dictionary:
	for place: Dictionary in Messages.world_static(_world)["places"]:
		if place["id"] == id:
			return place
	return {}


func test_a_site_survives_a_restart_at_both_detail_levels() -> void:
	_build("house", "well")
	_build("storehouse", "forest_1")
	for i in 400:
		_world.step()
	var store := SaveStore.new(DIR)
	assert_true(store.write(_world), store.error)
	var loaded := NewWorld.create(_config(PLENTY))
	assert_eq(loaded.restore(store.read(store.path_for(_world.world_id))), "")
	loaded.set_light(true)
	for i in 2 * DAY:
		_world.step()
		loaded.step()
		if i % 60 != 0:
			continue
		for place: Place in _world.entities_of("place"):
			var other: Place = loaded.entities[place.id]
			if [other.project, other.stock] != [place.project, place.stock]:
				fail_test("%s differs at tick %d" % [place.id, _world.tick])
				return
		for villager: Villager in _world.entities_of("villager"):
			var other := loaded.entities[villager.id] as Villager
			if [other.activity, other.needs] != [villager.activity, villager.needs]:
				fail_test("%s differs at tick %d" % [villager.id, _world.tick])
				return
	assert_true(_world.entities["storehouse_1"].is_built())
