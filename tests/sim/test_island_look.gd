extends GutTest
## What the first try on a real screen asked for (#453): the forest, names, the shore, stages of
## a building, and lamplight only in the dark.

const Forest := preload("res://client/forest.gd")
const Hills := preload("res://client/hills.gd")
const IslandView := preload("res://client/island_view.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const ViewModel := preload("res://client/view_model.gd")

const SPEED := {"mode": "normal", "until_tick": null, "until_text": null}

var _model: ViewModel
var _view: IslandView


func before_each() -> void:
	_model = ViewModel.new()
	_view = add_child_autofree(IslandView.new(_model))
	_view.set_process(false)


func _place(id: String, x: float, z: float, radius: float) -> Dictionary:
	return {"id": id, "label": id, "x": x, "z": z, "radius": radius, "provides": []}


func _show(places: Array, more := {}) -> void:
	var who := [
		{"id": "tom", "name": "Tom", "family": "a"}, {"id": "ana", "name": "Ana", "family": "b"}
	]
	_model.apply("world_static", {"island_radius": 60.0, "places": places, "villagers": who}, 0)
	_snapshot(more)


func _snapshot(more: Dictionary) -> void:
	var body := {"time_text": "summer day 1, year 1, 12:00", "speed": SPEED, "villagers": []}
	_model.apply("snapshot", body.merged(more, true), 1)
	_view._process(10.0)


func _level(centimetres: int) -> Dictionary:
	var heights := range(3600).map(func(_i: int) -> int: return centimetres)
	return {"size": 60, "cell": 2.0, "heights": heights, "trodden": [], "water": []}


func test_the_forest_is_trees_that_become_stumps() -> void:
	_show([_place("forest_1", -35, 25, 6)])
	var forest := _view.place_shapes["forest_1"] as Forest
	assert_gt(forest.standing(), 10)
	var oaks := forest._trees.filter(func(tree: PlacedModel) -> bool: return tree.size().end.y > 7)
	assert_lte(oaks.size(), Forest.MOST_OAKS)
	var all := forest.standing()
	for tree in forest._trees + forest._stumps:
		var out := Vector2(tree.position.x, tree.position.z).length()
		assert_lt(out, 6.0, "inside the circle that people walk around")
	var counts := []
	for left: int in [600, 300, 1, 0]:
		_snapshot({"resources": {"forest_1": left}})
		counts.append(forest.standing())
		var stumps := forest._stumps.filter(func(one: Node3D) -> bool: return one.visible)
		assert_eq(stumps.size(), all - forest.standing())
	assert_eq([counts[0], counts[3]], [all, 0])
	assert_almost_eq(counts[1], all / 2, 1)
	assert_eq(counts[2], 1, "a last one while there's any wood")


func test_the_same_forest_grows_everywhere() -> void:
	var library := ModelLibrary.new()
	var spots := []
	for id: String in ["forest_1", "forest_1"]:
		var forest := library.of_place(_place(id, 0, 0, 6)) as Forest
		spots.append(forest._trees.map(func(tree: Node3D) -> Transform3D: return tree.transform))
		forest.free()
	assert_eq(spots[0], spots[1])
	assert_null(ModelLibrary.new("").of_place(_place("forest_1", 0, 0, 6)), "a box without models")


func test_names_show_where_the_mouse_is() -> void:
	var tom := {"id": "tom", "x": 0.0, "z": 0.0, "activity": "", "needs": {}}
	var ana := tom.merged({"id": "ana", "x": 12.0}, true)
	_show([_place("well", 0, -10, 1.5), _place("quarry_1", 30, -30, 5)], {"villagers": [tom, ana]})
	_view._camera.look_at_from_position(Vector3(0, 12, 14), Vector3.ZERO)
	var shown := func() -> Array:
		var all := _view.place_shapes.merged(_view.bodies)
		return all.keys().filter(func(id: String) -> bool: return all[id].get_child(0).visible)
	_view.show_names(_view._camera.unproject_position(Vector3(0, 1, 0)))
	assert_eq(shown.call(), ["tom"])
	_view.show_names(_view._camera.unproject_position(Vector3(0, 1, -10)))
	assert_eq(shown.call(), ["well"])
	_view.show_names(Vector2.INF)
	assert_eq(shown.call(), [], "the mouse is on a panel")
	_model.selected = "ana"
	_view.show_names(Vector2.INF)
	assert_eq(shown.call(), ["ana"])
	for shape: Node3D in _view.bodies.values() + _view.place_shapes.values():
		var label := shape.get_child(0) as Label3D
		assert_true(label.fixed_size, "one size")
		assert_true(label.no_depth_test, "all of it or nothing")


func test_nobody_who_is_hidden_has_a_name() -> void:
	var tom := {"id": "tom", "x": 20.0, "z": -5.0, "activity": "", "needs": {}}
	var house := _place("h", 20, 0, 4).merged({"building": "house", "w": 6, "d": 5}, true)
	_show([house], {"villagers": [tom, tom.merged({"id": "ana", "x": 20.6}, true)]})
	var spot := Vector3(20, 0.9, -5)
	for case: Array in [[Vector3(20, 3, 14), false], [Vector3(20, 3, -14), true]]:
		_view._camera.look_at_from_position(case[0], spot)
		_view.show_names(_view._camera.unproject_position(spot))
		assert_eq(_view.bodies["tom"].get_child(0).visible, case[1])
		assert_false(_view.bodies["ana"].get_child(0).visible, "only the closest one's")
	_model.apply("ground", _hill_at(-10.0), 1)
	_view._process(0.1)
	_view._camera.look_at_from_position(Vector3(20, 3, -20), spot)
	_view.show_names(_view._camera.unproject_position(spot))
	assert_false(_view.bodies["tom"].get_child(0).visible, "behind a hill")


## A long hill along x.
func _hill_at(z: float) -> Dictionary:
	var ground := _level(0)
	ground["heights"] = range(3600).map(
		func(i: int) -> int: return 600 if absf((i / 60 - 29.5) * 2.0 - z) < 2.0 else 0
	)
	return ground


func test_places_on_the_shore_look_out_to_sea() -> void:
	_show([_place("fishing_spot", 0, 52, 2), _place("shell_beach", -36, 44, 3)])
	var flat := _view.place_shapes["fishing_spot"] as PlacedModel
	assert_true(flat.is_showing("water"), "a flat island has no shore")
	_model.apply("ground", _level(200), 1)
	_view._process(0.1)
	for id: String in ["fishing_spot", "shell_beach"]:
		var model := _view.place_shapes[id] as PlacedModel
		assert_false(model.is_showing("water"))
		assert_almost_eq(model.position.y, Hills.SEA_LEVEL, 0.1)
		var ground := _model.hills.height_at(model.position.x, model.position.z)
		assert_true(not model.is_showing("sand") or model.position.y > ground, "sand on top")
		var out := Vector2(model.position.x, model.position.z).normalized()
		var sea := -Vector2(sin(model.rotation.y), cos(model.rotation.y))
		assert_almost_eq(sea.dot(out), 1.0, 0.001)
		for metres in range(4, 20):
			var at := Vector2(model.position.x, model.position.z) + out * metres
			assert_lt(_model.hills.height_at(at.x, at.y), Hills.SEA_LEVEL, "open water")
		var inland := Vector2(model.position.x, model.position.z) - out * 1.5
		assert_almost_eq(_model.hills.height_at(inland.x, inland.y), Hills.SEA_LEVEL, 0.1)


func _site(stage: int, progress: float) -> PlacedModel:
	var project := _place("house_1", 20, 0, 4)
	project.merge({"building": "house", "w": 6, "d": 5, "stage_label": "?"})
	project.merge({"stage": stage, "progress": progress})
	_snapshot({"projects": [project], "time_text": "summer day 1, year 1, 23:00"})
	return _view.project_shapes["house_1"] as PlacedModel


func _built(model: PlacedModel, part: String) -> float:
	return model._parts[part][0].get_instance_shader_parameter("built")


func test_a_foundation_is_whole_from_the_start_and_the_roof_waits() -> void:
	_show([])
	var site := _site(0, 0.01)
	assert_almost_eq(_built(site, "foundation"), site._box_of(["foundation"]).end.y, 0.01)
	site = _site(1, 0.6)
	assert_lt(_built(site, "walls"), site._box_of(["walls"]).end.y)
	assert_false(site.is_showing("roof"))
	assert_true(site.is_showing("walls"))
	for part: String in ["foundation", "walls"]:
		assert_eq(site._parts[part][0].get_instance_shader_parameter("lit"), 0.0, "no glow")


func test_lamps_are_as_bright_as_it_is_dark() -> void:
	var cases := {"12:00": 0.0, "18:59": 0.0, "21:30": 1.0, "02:00": 1.0, "06:30": 0.0, "": 0.0}
	for clock: String in cases:
		_model.time_text = "summer day 1, year 1, " + clock
		assert_almost_eq(_model.darkness(), cases[clock], 0.001, clock)
	_model.minute_of_day = 720
	assert_eq(_model.darkness(), 0.0, "the sim's own number comes first")
	_model.minute_of_day = -1
	_model.time_text = "summer day 1, year 1, 20:15"
	assert_almost_eq(_model.darkness(), 0.5, 0.001)
	var house := _place("h", 20, 0, 4).merged({"provides": ["sleep"]}, true)
	var home := {"place": "h", "beds": 4, "residents": [], "lamp": true}
	_show([house], {"houses": [home]})
	var lamp: OmniLight3D = (_view.place_shapes["h"] as PlacedModel)._lamps[0]
	assert_eq(lamp.light_energy, 0.0, "at noon")
	_snapshot({"houses": [home], "time_text": "summer day 1, year 1, 22:00"})
	assert_almost_eq(lamp.light_energy, 1.5, 0.001)


func test_night_falls_softly_in_fast_speed() -> void:
	_show([])
	_model.time_text = "summer day 1, year 1, 23:00"
	_view._process(0.1)
	assert_between(_view._darkness, 0.01, 0.2)


func test_shadows_are_fine_close_by_and_reach_far_from_above() -> void:
	var sun: DirectionalLight3D = autofree(DirectionalLight3D.new())
	IslandView.fit_shadows(sun, 3.0)
	assert_eq(sun.directional_shadow_max_distance, 80.0)
	assert_almost_eq(sun.shadow_normal_bias, 1.0, 0.001)
	assert_almost_eq(sun.shadow_bias, 0.05, 0.001)
	IslandView.fit_shadows(sun, 45.0)
	assert_gt(sun.directional_shadow_max_distance, 180.0, "as the app opens")
