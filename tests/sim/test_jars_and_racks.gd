extends "board_test.gd"
## What the god said "build it" to on the first village's board (#706, #707): clay jars and a drying
## rack. The first building of a fulfilment is what the village puts up next.

const Place := preload("res://place.gd")
const VillageNeeds := preload("res://village_needs.gd")

const SPOIL := 0.05


func _made(what: String, request := "request-1") -> Array:
	var made := {"world": _world.world_id, "request": request, "made": [what]}
	return [made.merged({"line": "The god showed them how"})]


func _asked_and_granted() -> void:
	_post_idea("mira", "Clay storage jars")
	_world.requests.answer("request-1", "build_it", _world)


func _hours(count: int) -> void:
	for i in count * 60:
		_world.step()


func _built(id: String) -> Array:
	return _world.entities_of("place").filter(
		func(place: Place) -> bool: return place.building == id
	)


func test_what_he_said_yes_to_is_built_next_to_the_store() -> void:
	_stock("clay", 80)
	_stock("wood", 40)
	_stock("food", 900)
	_asked_and_granted()
	assert_true(_world.requests.close_made(_made("clay_jars"), _world))
	assert_eq(_open(), [], "the wish is off the board")
	assert_eq(_memories()[-1], [["mira"], "The god showed them how"])
	assert_eq(_world.self_build.wanted, ["clay_jars"] as Array[String])
	_hours(1)
	var jars: Array = _built("clay_jars")
	assert_eq(jars.size(), 1, "within the hour, not only tomorrow morning")
	var store: Place = _world.entities["food_store"]
	assert_lt(jars[0].position.distance_to(store.position), 20.0)
	for i in 3 * 24:
		_hours(1)
		if jars[0].is_built():
			break
	assert_true(jars[0].is_built(), "and it stands within a few days")
	assert_eq(_world.self_build.wanted, [] as Array[String], "once is enough")
	assert_has(
		_world.chronicle.lines_since(-1, 200),
		"The Holts started a row of clay jars by the food store"
	)
	assert_eq(_built("clay_jars").size(), 1)


func test_without_the_goods_it_waits_and_nothing_else_is_forgotten() -> void:
	for item: String in ["clay", "wood"]:
		_world.entities["food_store"].stock.erase(item)
	for place: Place in _world.entities_of("place"):
		if place.resource.get("item") == "clay":
			place.left = 0.0
			place.resource["regrow_per_day"] = 0.0
	_asked_and_granted()
	_world.requests.close_made(_made("clay_jars"), _world)
	_hours(30)
	assert_eq(_built("clay_jars"), [], "nobody has clay, and none can be had")
	assert_eq(_world.self_build.wanted, ["clay_jars"] as Array[String])


func test_an_idea_that_is_no_building_or_there_already_starts_nothing() -> void:
	_stock("wood", 40)
	_stock("fibre", 40)
	_asked_and_granted()
	_world.requests.close_made(_made("bread"), _world)
	assert_eq(_world.self_build.wanted, [] as Array[String])
	Construction.begin("drying_rack", Vector2(25, 25), _world)
	_world.self_build.want("drying_rack", _world)
	assert_eq(_world.self_build.wanted, [] as Array[String], "they're at it already")


func test_each_kind_of_keeping_food_counts_once_and_they_add_up() -> void:
	var store: Place = _world.entities["food_store"]
	var spoils := func() -> float:
		store.stock = {"food": 1000}
		store.spoiling = {}
		_world.stores.made["food"] = 1000
		_world.stores.used["food"] = 0
		_world._tick += DAY - _world.calendar.minute_of_day(_world.tick)
		_world.stores.step(_world)
		return (1000 - store.stock["food"] + store.spoiling["food"]) / 1000.0
	assert_almost_eq(spoils.call(), SPOIL, 0.0001)
	for step: Array in [["drying_rack", 0.2], ["drying_rack", 0.2], ["clay_jars", 0.1]]:
		var spot := Construction.find_site(step[0], null, _world)
		Construction.begin(step[0], spot, _world).finish(Construction.kind(step[0])["place"])
		assert_almost_eq(spoils.call(), SPOIL * step[1], 0.0001, "%s" % [step])


func test_a_village_with_a_rack_still_wants_jars() -> void:
	_stock("food", 90)
	var wants := func() -> Array:
		var all: Array = ["drying_rack", "clay_jars"]
		return VillageNeeds.find(all, _world).map(
			func(need: Dictionary) -> String: return need["building"]
		)
	assert_eq(wants.call(), ["drying_rack"], "the best comes first, one at a time")
	Construction.begin("drying_rack", Vector2(25, 25), _world).finish(
		Construction.kind("drying_rack")["place"]
	)
	assert_eq(wants.call(), ["clay_jars"])


## In Graeson's village a new field won every morning, while 5 % of the food rotted each day.
func test_a_rack_comes_before_yet_another_field() -> void:
	_stock("food", 30)
	var needs := func() -> Array:
		return VillageNeeds.find(["field", "drying_rack", "clay_jars"], _world).map(
			func(need: Dictionary) -> String: return need["building"]
		)
	var field := Construction.kind("field")
	var fields := func() -> int: return _built("field").size()
	assert_eq(needs.call()[0], "field", "the first fields come before everything")
	for i in 40:  # after a year in which the wild gave little, they want four
		_world.food_year.days.append({"crops": 10, "wild": 0, "lost": 0})
	while fields.call() * 3 < 8:
		Construction.begin("field", Construction.find_site("field", null, _world), _world).finish(
			field["place"]
		)
	assert_eq(needs.call(), ["drying_rack", "field"])
	Construction.begin("drying_rack", Vector2(25, 25), _world).finish(
		Construction.kind("drying_rack")["place"]
	)
	assert_eq(needs.call(), ["field", "clay_jars"], "and then it's fields again")


func test_it_is_kept_in_a_save() -> void:
	_world.self_build.wanted.assign(["clay_jars"])
	var store := SaveStore.new("user://test_wanted")
	assert_true(store.write(_world), store.error)
	var saved := store.read(store.path_for(_world.world_id))
	var loaded := NewWorld.create(Content.load_object("config", "world"))
	assert_eq(loaded.restore(saved), "")
	assert_eq(loaded.self_build.wanted, ["clay_jars"] as Array[String])
	saved.erase("wanted_buildings")
	assert_eq(loaded.restore(saved), "")
	assert_eq(loaded.self_build.wanted, [] as Array[String], "an older save")
