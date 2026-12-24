extends GutTest
## The PC app's models (#383): which one a place gets, and that it shows what the sim says.

const IslandView := preload("res://client/island_view.gd")
const Materials := preload("res://client/look/materials.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const ViewModel := preload("res://client/view_model.gd")

const SPEED := {"mode": "normal", "until_tick": null, "until_text": null}

var _model: ViewModel
var _view: IslandView


func before_each() -> void:
	_model = ViewModel.new()
	_view = add_child_autofree(IslandView.new(_model))


func _place(id: String, more := {}) -> Dictionary:
	var place := {"id": id, "label": id, "x": 20.0, "z": 0.0, "radius": 4.0, "provides": []}
	return place.merged(more, true)


func _building(id: String, kind: String) -> Dictionary:
	return _place(id, {"building": kind, "w": 6.0, "d": 5.0})


func _show(places: Array, snapshot := {}) -> void:
	_model.apply("world_static", {"island_radius": 60.0, "places": places, "villagers": []}, 0)
	_snapshot(snapshot)


func _snapshot(more: Dictionary) -> void:
	var body := {"time_text": "", "speed": SPEED, "villagers": []}
	_model.apply("snapshot", body.merged(more, true), 1)
	_view._process(0.0)


func _project(progress: float, more := {}) -> Dictionary:
	var stage := mini(int(progress * 3), 2)
	var project := _building("house_1", "house")
	project.merge({"stage": stage, "stage_label": "?", "progress": progress})
	return project.merged(more, true)


func _drawn(id: String) -> PlacedModel:
	return _view.place_shapes[id] as PlacedModel


func test_a_place_gets_the_model_of_its_content_id() -> void:
	_show([_building("house_1", "house"), _place("well", {"x": 0.0}), _place("old_ruin")])
	assert_true(_drawn("house_1").is_showing("roof"))
	assert_not_null(_drawn("well"))
	assert_null(_drawn("old_ruin"), "nobody has made one, so it's a box")
	assert_true(_view.place_shapes["old_ruin"] is MeshInstance3D)


func test_homes_and_the_food_store_from_the_first_day_have_one_too() -> void:
	_show(
		[_place("fenn_house", {"provides": ["sleep"]}), _place("food_store", {"provides": ["eat"]})]
	)
	assert_true(_drawn("fenn_house").has_spot("smoke"))
	assert_true("goods" in _drawn("food_store").parts())


func test_a_well_that_they_dug_looks_like_the_first_one() -> void:
	_show([_place("well", {"x": 0.0}), _building("dug_well_1", "dug_well")])
	assert_not_null(_drawn("dug_well_1"))
	assert_eq(_drawn("dug_well_1").parts(), _drawn("well").parts())


func test_the_same_place_always_gets_the_same_variant() -> void:
	var files := ["house", "house_02", "house_03", "house_04"]
	var chosen := range(1, 5).map(
		func(i: int) -> String: return ModelLibrary.file_for({"id": "house_%d" % i}, files)
	)
	assert_eq(chosen, ["house_02", "house_03", "house_04", "house"], "on every device")


func test_an_era_without_its_own_model_has_the_one_before() -> void:
	var library := ModelLibrary.new()
	var model := library.of_place(_building("well_1", "well").merged({"era": "renaissance"}))
	assert_not_null(model)
	model.free()
	assert_null(library.of_place(_building("windmill_1", "windmill")), "a newer server's")


func test_without_models_it_draws_boxes() -> void:
	_view.use_models(ModelLibrary.new(""))
	_show([_building("house_1", "house")], {"projects": [_project(0.5, {"id": "house_2"})]})
	assert_eq((_view.place_shapes["house_1"] as MeshInstance3D).mesh.size, Vector3(6, 3, 5))
	assert_eq((_view.project_shapes["house_2"] as MeshInstance3D).mesh.size, Vector3(6, 1.5, 5))
	_view.use_models(ModelLibrary.new())
	_view._process(0.0)
	assert_not_null(_drawn("house_1"))


func test_the_front_looks_at_the_well_in_quarter_turns() -> void:
	var cases := {Vector2(0, -20): 0.0, Vector2(-20, 3): 90.0, Vector2(20, -4): -90.0}
	for at: Vector2 in cases:
		assert_almost_eq(rad_to_deg(ModelLibrary.turn_to_well(at)), cases[at], 0.01, str(at))
	assert_almost_eq(absf(ModelLibrary.turn_to_well(Vector2(2, 20))), PI, 0.001)
	assert_eq(ModelLibrary.turn_to_well(Vector2.ZERO), 0.0)
	_show([_building("field_1", "field"), _building("house_1", "house")])
	assert_eq(_drawn("field_1").rotation.y, 0.0, "a field stays on its footprint")
	assert_almost_eq(_drawn("house_1").rotation.y, -PI / 2.0, 0.001)


## How high a part is built, as the shader has it.
func _built(model: PlacedModel, part: String) -> float:
	return model._parts[part][0].get_instance_shader_parameter("built")


func test_a_project_shows_its_stages_and_the_current_one_grows() -> void:
	_show([], {"projects": [_project(0.4)]})
	var site := _view.project_shapes["house_1"] as PlacedModel
	assert_true(site.is_showing("foundation"))
	assert_true(site.is_showing("walls"))
	assert_false(site.is_showing("roof"))
	assert_false(site.is_showing("flowers"), "only once it's done")
	var growing: ShaderMaterial = site._parts["walls"][0].get_surface_override_material(0)
	var done: ShaderMaterial = site._parts["foundation"][0].get_surface_override_material(0)
	assert_string_ends_with(growing.shader.resource_path, "growing.gdshader")
	assert_string_ends_with(done.shader.resource_path, "painted.gdshader")
	assert_eq(growing.get_shader_parameter("palette"), done.get_shader_parameter("palette"))
	var before := _built(site, "walls")

	_snapshot({"projects": [_project(0.6)]})
	assert_eq(_view.project_shapes["house_1"], site, "the same model goes on growing")
	assert_gt(_built(site, "walls"), before)
	assert_eq((site.get_child(0) as Label3D).text, "House_1\nnobody is working on it")
	_snapshot({"projects": [_project(1.0)]})
	assert_true(site.is_showing("roof"))
	var top: float = site._parts["roof"][0].get_aabb().end.y
	assert_almost_eq(_built(site, "roof"), top, 0.01)
	var walls: ShaderMaterial = site._parts["walls"][0].get_surface_override_material(0)
	assert_eq(walls, done)


func test_a_model_in_one_piece_goes_up_as_a_whole() -> void:
	var project := _project(0.3)
	project.merge({"id": "monument_1", "building": "monument"}, true)
	_show([], {"projects": [project]})
	var site := _view.project_shapes["monument_1"] as PlacedModel
	assert_true(site.is_showing("body"))
	var before := _built(site, "body")
	_snapshot({"projects": [project.merged({"progress": 1.0}, true)]})
	assert_gt(_built(site, "body"), before)
	assert_almost_eq(_built(site, "body"), site.size().end.y, 0.01)


func test_a_finished_house_keeps_the_face_it_was_built_with() -> void:
	var library := ModelLibrary.new()
	var site := library.of_place(_project(0.5))
	var house := library.of_place(_building("house_1", "house"))
	assert_eq(site.size(), house.size())
	assert_eq(site.transform, house.transform)
	site.free()
	house.free()


func test_a_field_shows_its_crop() -> void:
	var field := _building("field_1", "field")
	_show([field])
	for state: String in ["empty", "planted", "growing", "ripe", "flooded"]:
		_snapshot({"fields": [{"place": "field_1", "state": state}]})
		for part: String in ["cleared ground", "planted", "growing", "ripe"]:
			assert_eq(_drawn("field_1").is_showing(part), part == state, state)
		assert_true(_drawn("field_1").is_showing("turned soil"))
		assert_true(_drawn("field_1").is_showing("fence"))


func test_a_gathering_place_shows_how_much_is_left() -> void:
	_show([_place("berry_bushes")])
	assert_true(_drawn("berry_bushes").is_showing("full"), "an older sim says nothing")
	var cases := {60: "full", 41: "full", 40: "half", 21: "half", 20: "low", 1: "low", 0: "none"}
	for count: int in cases:
		_snapshot({"resources": {"berry_bushes": count}})
		for part: String in ["full", "half", "low"]:
			assert_eq(_drawn("berry_bushes").is_showing(part), part == cases[count], str(count))
		assert_true(_drawn("berry_bushes").is_showing("bushes"))


func test_smoke_and_lamplight_follow_the_hearth_and_the_lamp() -> void:
	_show([_place("fenn_house", {"provides": ["sleep"]})])
	var house := _drawn("fenn_house")
	assert_false(house.has_smoke() or house.has_lamplight(), "an older sim says nothing")
	for state: Array in [[true, false], [false, true], [true, true], [false, false]]:
		var home := {"place": "fenn_house", "beds": 4, "residents": []}
		_snapshot({"houses": [home.merged({"hearth": state[0], "lamp": state[1]})]})
		assert_eq([house.has_smoke(), house.has_lamplight()], state)
		if house._fade != null:
			house._fade.custom_step(PlacedModel.LAMP_FADES)
		var glow: float = house._parts["walls"][0].get_instance_shader_parameter("lit")
		assert_eq(glow, 1.0 if state[1] else 0.0)


func test_an_empty_store_looks_empty() -> void:
	_show([_place("food_store", {"provides": ["eat"]})], {"stores": {"food_store": {"food": 0}}})
	var food: PlacedModel = _view._stocks._stacks["food_store/stock_food"]
	assert_eq(food.get_parent(), _drawn("food_store"))
	var shows := func() -> bool:
		return ["low", "half", "full"].any(
			func(state: String) -> bool: return food.is_showing(state)
		)
	assert_false(shows.call())
	_snapshot({"stores": {"food_store": {"food": 3}}})
	assert_true(shows.call())
	assert_false(_drawn("food_store").is_showing("goods"), "only one heap")


func test_every_model_has_its_levels_of_detail() -> void:
	var known: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string(ModelLibrary.FOLDER.path_join("models.json"))
	)
	var library := ModelLibrary.new()
	for id: String in known["medieval"]:
		if "files" not in known["medieval"][id]:
			continue  # a forest, which is many models
		var model := library.make(id, {"id": "a", "x": 0.0, "z": 0.0})
		assert_not_null(model, id)
		var ranges := {}
		for part: String in model.parts():
			for mesh: MeshInstance3D in model._parts[part]:
				var level := String(mesh.name).right(1)
				ranges[level] = [mesh.visibility_range_begin, mesh.visibility_range_end]
		assert_eq(ranges["0"][0], 0.0)
		assert_eq(ranges["0"][1], ranges["1"][0], "no gap between them")
		assert_eq(ranges["1"][1], ranges["2"][0], "no gap between them")
		assert_gt(ranges["1"][1], ranges["1"][0])
		assert_eq(ranges["2"][1], 0.0, "however far away")
		model.free()


func test_what_has_not_changed_is_not_drawn_again() -> void:
	var well := _place("well", {"x": 0.0})
	_show([well, _building("house_1", "house")])
	var before := _drawn("well")
	var house := _drawn("house_1")
	_show([well.duplicate(), _building("house_1", "workshop"), _building("house_2", "house")])
	assert_eq(_drawn("well"), before)
	assert_ne(_drawn("house_1"), house)
	_show([well])
	assert_eq(_view.place_shapes.keys(), ["well"])


func test_the_mouse_finds_a_place_by_the_size_of_its_model() -> void:
	_show([_building("house_1", "house"), _place("old_ruin", {"x": -20.0})])
	_view._camera.look_at_from_position(Vector3(20, 5, 30), Vector3(20, 2, 0))
	var middle := _view.get_viewport().get_visible_rect().size / 2.0
	assert_eq(_view.place_at(middle), "house_1")
	_view._camera.look_at_from_position(Vector3(-20, 30, 1), Vector3(-20, 0, 0))
	assert_eq(_view.place_at(middle), "old_ruin")
	_view._camera.look_at_from_position(Vector3(0, 30, 1), Vector3(0, 0, 0))
	assert_eq(_view.place_at(middle), "")


## A message with hills that go up by 10 cm for each metre along x.
func _ground() -> Dictionary:
	var heights := range(3600).map(func(i: int) -> int: return (i % 60) * 20)
	return {"size": 60, "cell": 2.0, "heights": heights, "trodden": [], "water": []}


func test_everything_stands_on_the_hills() -> void:
	_show([_building("house_1", "house"), _place("old_ruin", {"x": -20.0})])
	var flat := _view.place_shapes["old_ruin"].position.y
	assert_eq(_drawn("house_1").position.y, 0.0)
	_model.apply("ground", _ground(), 1)
	var grave := {"id": "g", "name": "G", "age": 60, "cause": "hunger", "x": 0.0, "z": 9.0}
	_model.apply("graves", {"graves": [grave]}, 1)
	var tom := {"id": "tom", "x": 10.0, "z": 0.0, "activity": "", "needs": {}}
	_snapshot({"villagers": [tom], "projects": [_project(0.5, {"id": "house_2", "x": 30.0})]})
	assert_almost_eq(_drawn("house_1").position.y, 7.9, 0.001)
	assert_almost_eq(_view.place_shapes["old_ruin"].position.y, flat + 3.9, 0.001)
	assert_almost_eq(_view.project_shapes["house_2"].position.y, 8.9, 0.001)
	assert_almost_eq(_view.grave_shapes["g"].position.y, 5.9, 0.001)
	assert_almost_eq(_view.bodies["tom"].position.y, 6.9, 0.001)
	assert_eq(_model.villager_on_line(Vector3(10, 7.5, 20), Vector3.FORWARD), "tom")
	assert_eq(_model.villager_on_line(Vector3(10, 0.5, 20), Vector3.FORWARD), "")
	assert_eq(_model.grave_on_line(Vector3(0, 6.2, 20), Vector3.FORWARD), grave)

	var cell := 30 * 60 + 35  # its middle is at 11, 1, where nothing is built
	_model.apply("ground", {"changed": [[cell, 500, 0, false], [99999, 1, 0, false]]}, 2)
	_model.hills.go(60.0)  # it takes a game minute (#541)
	_view._process(0.0)
	assert_almost_eq(_model.hills.height_at(11.0, 1.0), 5.0, 0.001)
	assert_almost_eq(_view.place_shapes["old_ruin"].position.y, flat + 3.9, 0.001, "not twice")
	_model.apply("welcome", {"time_text": "", "speed": SPEED}, 3)
	assert_eq(_model.hills.height_at(11.0, 1.0), 0.0, "another server may have none")


func test_every_effect_has_a_strength() -> void:
	var materials := Materials.new()
	for effect: String in ["wind", "smoke", "lamplight"]:
		assert_true(effect in materials._effects, effect)
	materials._effects = {"lamplight": 0.5}
	var lamp: OmniLight3D = autofree(materials.lamplight(true))
	assert_almost_eq(lamp.light_energy, 0.75, 0.001)
	assert_eq(materials.strength("a new one"), 1.0)
