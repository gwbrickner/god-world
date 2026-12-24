extends GutTest
## What grows by itself on the island, and what stands around a house (#384).

const IslandView := preload("res://client/island_view.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const ViewModel := preload("res://client/view_model.gd")
const Yard := preload("res://client/yard.gd")

const SPEED := {"mode": "normal", "until_tick": null, "until_text": null}
const SUMMER := "summer day 5, year 1, 12:00"

var _model: ViewModel
var _view: IslandView


func before_each() -> void:
	_start("one world")


func _start(world: String) -> void:
	_model = ViewModel.new()
	_view = add_child_autofree(IslandView.new(_model))
	_view.set_process(false)
	_view._daylight.set_process(false)
	_model.apply("welcome", {"world_id": world, "time_text": SUMMER, "speed": SPEED}, 0)


func _house(id: String, x: float, z: float) -> Dictionary:
	var house := {"id": id, "label": "", "x": x, "z": z, "radius": 4, "provides": ["sleep"]}
	return house.merged({"building": "house", "w": 6, "d": 5})


func _show(places: Array, more := {}, who := []) -> void:
	_model.apply("world_static", {"island_radius": 60.0, "places": places, "villagers": who}, 0)
	_snapshot(more)


func _snapshot(more := {}) -> void:
	var body := {"time_text": SUMMER, "speed": SPEED, "villagers": []}
	_model.apply("snapshot", body.merged(more, true), _model.tick + 1)
	_view._daylight.skip()
	_view._process(0.1)
	_view._plants.finish()


## Where every plant of these kinds stands. Without a graphics card a MultiMesh forgets what it
## was given, so this asks the plants themselves.
func _plants(kinds: Array) -> Array:
	var found := []
	for plants: Array in _view._plants._kept.values():
		for plant: Object in plants:
			if plant.kind in kinds:
				found.append(_view._plants._place_of(plant).origin)
	if "tree" in kinds:
		for tree: Node3D in _view._plants._drawn_trees.values():
			found.append(tree.position)
	return found


func _within(area: Rect2, spots: Array) -> int:
	return (
		spots
		. filter(func(spot: Vector3) -> bool: return area.has_point(Vector2(spot.x, spot.z)))
		. size()
	)


func test_the_same_world_has_the_same_plants() -> void:
	_show([])
	var kinds := ["grass", "daisy", "bush", "tree"]
	var first := _plants(kinds)
	assert_gt(first.size(), 3000)
	_start("one world")
	_show([])
	assert_eq(_plants(kinds).hash(), first.hash())
	_start("another world")
	_show([])
	assert_ne(_plants(kinds).hash(), first.hash())


func test_nothing_grows_where_people_build() -> void:
	_show([])
	var kinds := ["grass", "tall_grass", "daisy", "poppy", "buttercup", "clover", "bush", "tree"]
	var all := _plants(kinds).size()
	var field := {"id": "f", "label": "", "x": -30, "z": 0, "radius": 5, "provides": []}
	field.merge({"building": "field", "w": 8, "d": 6})
	var site := {"id": "house_9", "building": "house", "x": 0, "z": 30, "w": 6, "d": 5}
	site.merge({"label": "", "stage": 0, "stage_label": "", "progress": 0.0})
	_show([_house("house_1", 30.0, 0.0), field], {"projects": [site]})
	var graves := [{"id": "g", "name": "G", "age": 60, "cause": "hunger", "x": 9.0, "z": -20.0}]
	_model.apply("graves", {"graves": graves}, 1)
	_snapshot({"projects": [site]})
	var spots := _plants(kinds)
	assert_eq(_within(Rect2(28.1, -1.9, 3.8, 3.8), spots), 0, "the house")
	assert_eq(_within(Rect2(-33.8, -2.8, 7.6, 5.6), spots), 0, "the field")
	assert_eq(_within(Rect2(-3.0, 27.5, 6.0, 5.0), spots), 0, "the site")
	assert_eq(_within(Rect2(8.6, -20.8, 0.8, 1.6), spots), 0, "the grave")
	assert_gt(_within(Rect2(25.0, -5.0, 10.0, 10.0), spots), 30, "grass along the walls")
	_model.apply("graves", {"graves": []}, 1)
	_show([])
	assert_eq(_plants(kinds).size(), all, "and it all comes back")


func test_nothing_grows_through_the_earth_of_an_open_grave() -> void:
	_show([])
	var room := Rect2(8.6, -20.8, 0.8, 1.6)
	var kinds := ["grass", "grass_02", "daisies", "bush", "tall_grass", "clover"]
	var grave := {"id": "g", "name": "G", "age": 60, "cause": "hunger", "x": 9.0, "z": -20.0}
	_model.apply("graves", {"graves": [grave]}, 1)
	_snapshot({"funeral": {"villager_id": "g", "until_tick": 99}})
	assert_eq(_view.grave_shapes.size(), 0, "no stone yet")
	assert_false(_view._plants.is_free(Vector2(9.0, -20.0)))
	assert_eq(_within(room, _plants(kinds)), 0)
	_snapshot()
	assert_eq(_view.grave_shapes.size(), 1)
	assert_eq(_within(room, _plants(kinds)), 0, "nor afterwards")


func test_paths_and_the_beach_stay_bare() -> void:
	_show([])
	var trodden := []
	trodden.resize(3600)
	trodden.fill(0)
	for column in 60:
		trodden[35 * 60 + column] = 200  # from z 10 to 12
	var heights := range(3600).map(
		func(i: int) -> int:
			return -100 if Vector2(i % 60 - 29.5, i / 60 - 29.5).length() >= 30.0 else 60
	)
	var ground := {"size": 60, "cell": 2.0, "heights": heights, "trodden": trodden, "water": []}
	_model.apply("ground", ground, 0)
	_view._process(0.1)
	_view._plants.finish()
	var spots := _plants(["grass", "tall_grass", "daisy", "tree", "bush"])
	assert_eq(_within(Rect2(-60, 10.3, 120, 1.4), spots), 0, "the path")
	for spot: Vector3 in spots:
		if Vector2(spot.x, spot.z).length() > 60.5 or spot.y < -0.3:
			fail_test("something grows in the sea at %s" % spot)
	assert_almost_eq(spots[0].y, _model.hills.height_at(spots[0].x, spots[0].z), 0.01)


func test_only_what_changes_is_drawn_again() -> void:
	_show([])
	var before := _view._plants._drawn.duplicate()
	_show([_house("house_1", 30.0, 0.0)])
	var same := before.keys().filter(
		func(square: Vector2i) -> bool: return _view._plants._drawn.get(square) == before[square]
	)
	assert_gt(same.size(), before.size() - 6)


func test_winter_has_no_meadow() -> void:
	_show([_house("house_1", 30.0, 0.0)])
	var shown := func(kind: String) -> int:
		var found := 0
		for drawn: Array in _view._plants._drawn.values():
			for many: MultiMeshInstance3D in drawn:
				if many.get_meta("kind") == kind:
					found += many.multimesh.visible_instance_count
		return found
	var summer: int = shown.call("grass")
	assert_eq(shown.call("fallen_leaf"), 0)
	assert_true(_view.place_shapes["house_1"].is_showing("flowers"))
	_snapshot({"time_text": "autumn day 5, year 1, 12:00"})
	assert_gt(shown.call("fallen_leaf"), 500)
	_snapshot({"time_text": "winter day 5, year 1, 12:00"})
	assert_lt(shown.call("grass"), summer / 5)
	assert_eq(shown.call("daisy"), 0)
	assert_gt(shown.call("bush"), 5)
	assert_false(_view.place_shapes["house_1"].is_showing("flowers"), "empty boxes")


func _live(house: String, trades: Array, season := "summer") -> Array[String]:
	var ids := []
	for i in trades.size():
		_model.villagers["v%d" % i] = ViewModel.Villager.new()
		_model.villagers["v%d" % i].trade = trades[i]
		ids.append("v%d" % i)
	_model.homes = {house: {"place": house, "residents": ids}}
	return Yard.things_for(house, _model, season)


func test_the_yard_tells_who_lives_there() -> void:
	assert_true("chopping_block" in _live("h", ["woodcutter"]))
	assert_true("woodpile" in _live("h", ["woodcutter"]))
	assert_true("stone" in _live("h", ["stonecutter", "farmer"]))
	assert_true("food" in _live("h", ["healer"]))
	var by_trade := {
		"fisher": "net", "farmer": "farm_tools", "toolmaker": "tool", "healer": "yarrow"
	}
	by_trade.merge({"scholar": "books", "baker": "bread_basket"})
	for trade: String in by_trade:
		assert_true(by_trade[trade] in _live("h", [trade]), trade)
		assert_false(by_trade[trade] in _live("h", ["gatherer"]), trade)
	assert_true("berries" in _live("h", ["gatherer"]))
	assert_true("mushrooms" in _live("h", ["gatherer"], "autumn"))
	var both := _live("h", ["fisher", "stonecutter"])
	assert_lt(both.find("stone"), both.find("drying_fish"), "one thing of each before the second")
	assert_true(Yard.WASHING in _live("h", ["farmer", "farmer"]))
	var farmer := _live("h", ["farmer"])
	assert_false(Yard.WASHING in farmer, "somebody alone hangs it up inside")
	assert_false("woodpile" in farmer or "stone" in farmer)
	assert_true("woodpile" in _live("h", ["farmer"], "winter"), "for the fire")
	assert_eq(_live("h", ["farmer"]), farmer, "always the same")
	for i in 40:
		var things := _live("home_%d" % i, ["woodcutter", "healer", "stonecutter"], "winter")
		var on_the_ground := things.filter(
			func(thing: String) -> bool: return thing not in [Yard.CLOTH, Yard.HERBS]
		)
		assert_between(on_the_ground.size(), Yard.LEAST, Yard.MOST)
		var small := things.filter(func(thing: String) -> bool: return thing in Yard.THINGS)
		assert_lte(small.size(), Yard.MOST_BY_WALL)


func test_children_get_a_fenced_patch_and_old_people_a_bench() -> void:
	_live("h", ["farmer", ""])
	_model.villagers["v1"].looks = {"body": "child"}
	assert_true(Yard.BIG_PATCH in Yard.things_for("h", _model, "summer"))
	assert_true("toys" in Yard.things_for("h", _model, "summer"))
	_model.villagers["v1"].looks = {"body": "elder"}
	assert_false("toys" in Yard.things_for("h", _model, "summer"))
	assert_true("bench" in Yard.things_for("h", _model, "summer"))


func test_things_around_a_house_and_the_well_go_up_and_down_with_the_land() -> void:
	var tom := {"id": "tom", "x": 0.0, "z": 0.0, "activity": "", "needs": {}}
	var who := [{"id": "tom", "name": "", "family": "a"}]
	var homes := [{"place": "house_1", "beds": 4, "residents": ["tom"]}]
	var well := {"id": "well", "label": "The well", "x": 0.0, "z": 0.0, "radius": 2.0}
	_show([well, _house("house_1", 30.0, 0.0)], {"villagers": [tom], "houses": homes}, who)
	var yard: Node3D = _view.place_shapes["house_1"].get_node(Yard.YARD)
	assert_gt(_view._surroundings.square.get_child_count(), 3)
	for around: Node3D in [yard, _view._surroundings.square]:
		for mesh: MeshInstance3D in around.find_children("*", "MeshInstance3D", true, false):
			assert_eq(mesh.get_instance_shader_parameter("follows_land"), 1.0, mesh.name)
			assert_gte(mesh.extra_cull_margin, 4.0, "or it's gone at the edge of the picture")
			assert_eq(mesh.position, Vector3.ZERO, "the land is looked up under its middle")


func test_a_family_has_its_flowers_wherever_it_lives() -> void:
	var flowers := {}
	for family: String in ["holt", "reed", "fenn", "ash", "oak"]:
		for house: String in ["h", "other"]:
			_live(house, ["farmer"])
			_model.villagers["v0"].family = family
			var things := Yard.things_for(house, _model, "summer")
			var is_flower := func(thing: String) -> bool: return thing in Yard.FLOWERS
			var last: String = things.filter(is_flower)[0]
			assert_eq(flowers.get(family, last), last)
			flowers[family] = last
	assert_gt(
		flowers.values().filter(func(one: String) -> bool: return one != flowers["holt"]).size(), 0
	)


func test_candles_by_the_door_while_they_mourn() -> void:
	assert_false(Yard.CANDLES in _live("h", ["farmer"]))
	_model.villagers["v0"].mourns = true
	assert_eq(Yard.things_for("h", _model, "winter")[-1], Yard.CANDLES)
	var tom := {"id": "tom", "x": 0.0, "z": 0.0, "activity": "", "needs": {}, "mourns": true}
	var homes := [{"place": "house_1", "beds": 4, "residents": ["tom"]}]
	var who := [{"id": "tom", "name": "", "family": "a"}]
	_show([_house("house_1", 30.0, 0.0)], {"villagers": [tom], "houses": homes}, who)
	var house: PlacedModel = _view.place_shapes["house_1"]
	var walls := house.walls()
	var there: Array[Node] = house.get_node(Yard.YARD).get_children().filter(
		func(one: Node3D) -> bool: return one.position.z > walls.end.z
	)
	assert_eq(there.size(), 1)
	var aside: float = absf(there[0].position.x - house.door().position.x)
	assert_between(aside, 0.6, 1.2, "beside the door and not in it")


func test_a_new_house_gets_its_yard_day_by_day() -> void:
	_live("h", ["woodcutter", "healer"], "winter")
	var all := Yard.things_for("h", _model, "winter")
	for days in 10:
		var now := Yard.things_for("h", _model, "winter", days)
		var hangs := func(thing: String) -> bool: return thing in [Yard.CLOTH, Yard.HERBS]
		var hanging := [Yard.CLOTH, Yard.HERBS] if days > 0 else [Yard.HERBS]
		assert_eq(now.filter(hangs), hanging)
		var stands := func(thing: String) -> bool: return not hangs.call(thing)
		assert_eq(now.filter(stands), all.filter(stands).slice(0, days + 1))
	var place := _house("house_1", 30.0, 0.0)
	place["since"] = 1000
	_model.places = [place]
	for one: Array in [[1000, {"house_1": 0}], [1000 + 3 * 1440, {"house_1": 3}], [99999, {}]]:
		_model.tick = one[0]
		assert_eq(_view._surroundings._days(), one[1])
	place["since"] = 0
	_model.tick = 5
	assert_eq(_view._surroundings._days(), {}, "there from the beginning")


func test_flowers_at_the_front_corners_while_they_flower() -> void:
	var flowers := func(season: String) -> int:
		return (
			_live("h", ["farmer"], season)
			. filter(func(thing: String) -> bool: return thing in Yard.FLOWERS)
			. size()
		)
	assert_eq(flowers.call("summer"), 1)
	assert_eq(flowers.call("winter"), 0)


func test_houses_next_to_each_other_are_not_alike() -> void:
	var kinds := {}
	for i in 12:
		kinds[str(_live("house_%d" % i, ["farmer", "farmer"]))] = true
	assert_gt(kinds.size(), 6)


func test_a_washing_line_needs_ground_where_nobody_walks() -> void:
	var tom := {"id": "tom", "x": 0.0, "z": 0.0, "activity": "", "needs": {}}
	var ana := tom.merged({"id": "ana"}, true)
	var who := [tom, ana].map(
		func(one: Dictionary) -> Dictionary: return {"id": one["id"], "name": "", "family": "a"}
	)
	var homes := [{"place": "house_1", "beds": 4, "residents": ["tom", "ana"]}]
	var more := {"villagers": [tom, ana], "houses": homes}
	_show([_house("house_1", 30.0, 0.0)], more, who)
	var house: PlacedModel = _view.place_shapes["house_1"]
	var plots: Dictionary = house.get_node(Yard.YARD).get_meta("plots")
	assert_true(Yard.WASHING in plots)
	var line: Node3D = house.get_node(Yard.YARD).get_node(Yard.WASHING)
	var hangs := func() -> int:
		return (
			line
			. find_children("cloth_*_lod0", "MeshInstance3D", true, false)
			. filter(func(one: MeshInstance3D) -> bool: return one.visible)
			. size()
		)
	assert_eq(hangs.call(), 2, "as many as live there")
	for weather: String in ["rain", "snow"]:
		_model.weather = {"kind": weather}
		_view._surroundings.show_washing()
		assert_eq(hangs.call(), 0, weather)
	_model.weather = {"kind": "clear"}
	_view._surroundings.show_washing()
	assert_eq(hangs.call(), 2)
	var ground := Yard._ground_of(house, plots[Yard.WASHING], Yard.GROUND[Yard.WASHING])
	for plant: Vector3 in _plants(["grass", "grass_02", "daisies"]):
		assert_false(ground.grow(-0.5).has_point(Vector2(plant.x, plant.z)), "no grass in it")
	var others := []
	for i in 9:  # so close that there's no room for anything
		if i != 4:
			others.append(_house("near_%d" % i, 23.0 + i % 3 * 7.0, i / 3 * 6.0 - 6.0))
	_show([_house("house_1", 30.0, 0.0)] + others, more, who)
	house = _view.place_shapes["house_1"]
	assert_false(Yard.WASHING in house.get_node(Yard.YARD).get_meta("plots"))


func test_nobody_lives_there_and_weeds_grow_at_the_door() -> void:
	var things := _live("h", [])
	assert_eq(things.size(), Yard.WEEDS)
	assert_eq(things[0], "tall_grass")
	_model.homes = {}
	assert_eq(Yard.things_for("h", _model, "summer"), [] as Array[String], "an older sim")


func test_things_stand_close_to_the_wall_and_not_in_front_of_the_door() -> void:
	var who := [{"id": "tom", "name": "Tom", "family": "a"}]
	var tom := {"id": "tom", "x": 0.0, "z": 0.0, "activity": "", "needs": {}, "trade": "builder"}
	var homes := [{"place": "house_1", "beds": 4, "residents": ["tom"]}]
	_show([_house("house_1", 30.0, 0.0)], {"villagers": [tom], "houses": homes}, who)
	var house: Node3D = _view.place_shapes["house_1"]
	var yard := house.get_node(Yard.YARD)
	assert_gte(yard.get_child_count(), 2)
	var walls: AABB = house.walls()
	for thing: Node3D in yard.get_children():
		if thing.name.begins_with("vegetables") or thing.name.begins_with(Yard.WASHING):
			continue  # they have ground of their own
		if thing.name == Yard.CLOTH:
			continue  # that one hangs on the front
		var out := (Vector3(thing.position.x, 0.0, thing.position.z) - walls.get_center()).abs()
		var off := maxf(out.x - walls.size.x / 2.0, out.z - walls.size.z / 2.0)
		assert_between(off, 0.3, 0.8)
		assert_lt(thing.position.z, walls.end.z, "the front stays free")
	_snapshot({"villagers": [tom], "houses": homes})
	assert_eq(house.get_node(Yard.YARD), yard, "not set out again")


func test_a_change_is_spread_over_frames() -> void:
	_show([])
	var before := _plants(["grass"]).size()
	var trodden := range(3600).map(func(i: int) -> int: return 255 if i % 5 == 0 else 0)
	_model.worn.apply({"size": 60, "cell": 2.0, "trodden": trodden})
	_view._process(0.1)
	assert_eq(_plants(["grass"]).size(), before, "not in the same frame")
	for frame in 10:
		_view._plants._process(0.1)
	var some := _plants(["grass"]).size()
	assert_lt(some, before)
	_view._plants.finish()
	assert_lt(_plants(["grass"]).size(), some)
