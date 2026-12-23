extends GutTest
## The thick grass around the camera, clothes for the weather, and the setting for weaker
## graphics cards (#453).

const Carpet := preload("res://client/carpet.gd")
const Graphics := preload("res://client/graphics.gd")
const IslandView := preload("res://client/island_view.gd")
const Person := preload("res://client/person.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const ViewModel := preload("res://client/view_model.gd")

const SETTINGS := "user://gut_graphics.cfg"
const SPEED := {"mode": "normal", "until_tick": null, "until_text": null}
const SUMMER := "summer day 5, year 1, 12:00"

var _model: ViewModel
var _view: IslandView


func before_each() -> void:
	DirAccess.remove_absolute(SETTINGS)
	_model = ViewModel.new()
	_view = add_child_autofree(IslandView.new(_model))
	_view.set_process(false)
	_view._daylight.set_process(false)
	_model.apply("welcome", {"world_id": "meadow", "time_text": SUMMER, "speed": SPEED}, 0)


func after_each() -> void:
	DirAccess.remove_absolute(SETTINGS)


func _show(places := [], who := [], more := {}) -> void:
	_model.apply("world_static", {"island_radius": 60.0, "places": places, "villagers": who}, 0)
	_snapshot(more)


func _snapshot(more := {}) -> void:
	var body := {"time_text": SUMMER, "speed": SPEED, "villagers": []}
	_model.apply("snapshot", body.merged(more, true), _model.tick + 1)
	_view._daylight.skip()
	_view._process(0.1)
	_view._plants.finish()


func _paint() -> ShaderMaterial:
	return _view._library.materials().carpet()


func test_the_carpet_follows_the_camera_and_stays_away_from_buildings() -> void:
	var house := {"id": "home", "label": "", "x": 10.0, "z": 0.0, "radius": 4, "building": "house"}
	_show([house.merged({"provides": ["sleep"], "w": 6, "d": 5})])
	_view._camera.position = Vector3(20.0, 3.0, -7.0)
	_view._process(0.1)
	var carpet := _view._plants._carpets[0]
	assert_true(carpet.visible)
	var here := Vector2i((Vector2(20.0, -7.0) / carpet.HIGH["spacing"]).floor())
	assert_true(carpet.cells.has_point(here), "it's around the camera")
	assert_eq(_paint().get_shader_parameter("first"), carpet.cells.position)
	assert_eq(_paint().get_shader_parameter("in_a_row"), carpet.cells.size.x)
	assert_eq(carpet.multimesh.visible_instance_count, carpet.cells.get_area())
	var taken: Image = (_paint().get_shader_parameter("taken_map") as Texture2D).get_image()
	if taken != null and not taken.is_empty():
		var wide: float = _paint().get_shader_parameter("taken_area")
		var pixel := Vector2i((Vector2(10.0, 0.0) / wide + Vector2(0.5, 0.5)) * taken.get_width())
		assert_gt(taken.get_pixelv(pixel).r, 0.0)
		assert_eq(taken.get_pixelv(pixel + Vector2i(24, 24)).r, 0.0)
	_view._camera.position.y = 60.0
	_view._process(0.1)
	assert_false(carpet.visible, "nobody sees it from up there")


func test_the_carpet_leaves_out_nothing_that_the_camera_sees() -> void:
	const REACH := 20.0
	var camera: Camera3D = add_child_autofree(Camera3D.new())
	var random := RandomNumberGenerator.new()
	random.seed = 11
	var share := 0.0
	var missing := 0
	for i in 60:
		camera.position = Vector3(random.randf_range(-40, 40), random.randf_range(1, 20), 5.0)
		camera.rotation = Vector3(random.randf_range(-1.5, 0.3), random.randf_range(-PI, PI), 0.0)
		var seen := Carpet.seen_by(camera, REACH)
		share += seen.get_area() / pow(REACH * 2.0, 2.0) / 60.0
		for k in 200:
			var way := Vector2.from_angle(random.randf() * TAU) * random.randf() * REACH
			var spot := Vector3(camera.position.x + way.x, 0.0, camera.position.z + way.y)
			if camera.is_position_in_frustum(spot) and not seen.has_point(Vector2(spot.x, spot.z)):
				missing += 1
	assert_eq(missing, 0)
	assert_lt(share, 0.8, "what's behind the camera isn't drawn")


func test_looking_straight_down_shows_grass_all_around() -> void:
	var camera: Camera3D = add_child_autofree(Camera3D.new())
	camera.position = Vector3(3.0, 9.0, 4.0)
	camera.rotation.x = -PI / 2.0
	assert_eq(Carpet.seen_by(camera, 10.0), Rect2(-7.0, -6.0, 20.0, 20.0))


func test_low_grass_closes_the_gaps_close_by() -> void:
	_show()
	var low := _view._library.materials().carpet("low")
	assert_eq(low.get_shader_parameter("closed"), 1.0)
	assert_eq(_paint().get_shader_parameter("closed"), 0.0)
	assert_between(low.get_shader_parameter("reach"), 10.0, 14.0)
	assert_eq(low.get_shader_parameter("share"), _paint().get_shader_parameter("share"))


func test_the_artists_tuft_is_part_of_the_carpet() -> void:
	_show()
	var tuft: MultiMeshInstance3D = _view._plants._carpets[2]
	var arrays := tuft.multimesh.mesh.surface_get_arrays(0)
	assert_gt((arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size(), 200)
	var tips: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	assert_true(Array(tips).any(func(uv: Vector2) -> bool: return uv.y > 0.99), "it has tips")
	assert_true(Array(tips).any(func(uv: Vector2) -> bool: return uv.y < 0.01), "and a foot")


func test_drifts_of_flowers_show_from_far_away() -> void:
	_show()
	var bloom := _view._plants._bloom
	var strong := 0
	for i in bloom.get_width() * bloom.get_width():
		strong += int(bloom.get_pixel(i % bloom.get_width(), i / bloom.get_width()).a > 0.5)
	assert_gt(strong, 200)
	var ground := _view._library.materials().ground()
	assert_not_null(ground.get_shader_parameter("flower_map"))
	assert_gt(ground.get_shader_parameter("in_bloom"), 0.5)
	_snapshot({"time_text": "winter day 5, year 1, 12:00"})
	assert_eq(ground.get_shader_parameter("in_bloom"), 0.0)


func test_less_grass_in_winter_and_on_weaker_cards() -> void:
	_show()
	var summer: float = _paint().get_shader_parameter("share")
	_snapshot({"time_text": "winter day 5, year 1, 12:00"})
	assert_lt(_paint().get_shader_parameter("share"), summer * 0.6)
	_view.thin_plants(Graphics.PLANTS[Graphics.LIGHT])
	_snapshot()
	assert_almost_eq(_paint().get_shader_parameter("share"), summer * 0.5, 0.001)


func test_high_grass_is_gone_when_snow_lies() -> void:
	_show([], [], {"time_text": "winter day 5, year 1, 12:00"})
	var look: Dictionary = _view._daylight.look
	assert_eq(_view._plants._shares(look)["tall_grass"], 0.0)
	assert_gt(_view._plants._shares(look)["grass"], 0.0)


func test_the_detail_is_remembered_until_another_is_picked() -> void:
	assert_eq(Graphics.picked([], SETTINGS), Graphics.FULL)
	assert_eq(Graphics.picked(["--graphics=light"], SETTINGS), Graphics.LIGHT)
	assert_eq(Graphics.picked(["--graphics=best"], SETTINGS), Graphics.LIGHT, "no such thing")
	assert_eq(Graphics.picked([], SETTINGS), Graphics.LIGHT)
	assert_eq(Graphics.picked(["--graphics=full"], SETTINGS), Graphics.FULL)


func test_people_dress_for_the_weather() -> void:
	var mira := {"id": "mira", "name": "Mira Holt", "family": "Holt", "age": 30, "sex": "f"}
	var at := {"id": "mira", "x": 0.0, "z": 0.0, "activity": "", "needs": {}}
	_show([], [mira], {"villagers": [at]})
	var person := _view._crowd.bodies["mira"] as Person
	assert_not_null(person)
	var shown := func() -> Array[String]: return person._parts_for("idle")
	assert_does_not_have(shown.call(), "hood")
	var rain := {"villagers": [at], "weather": {"kind": "rain", "temperature": 9}}
	_snapshot(rain)
	assert_eq(_view._crowd.bodies["mira"], person, "the same person, in other clothes")
	assert_has(shown.call(), "hood")
	assert_has(shown.call(), "cape")
	var visible_now := person._meshes.filter(func(mesh: Node3D) -> bool: return mesh.visible)
	assert_true(visible_now.any(func(mesh: Node) -> bool: return mesh.name.begins_with("cape")))
	_snapshot({"villagers": [at], "time_text": "winter day 2, year 1, 12:00"})
	assert_has(shown.call(), "mittens")
	assert_does_not_have(shown.call(), "cape")
	_snapshot({"villagers": [at]})
	assert_does_not_have(shown.call(), "mittens")


func test_the_date_comes_as_numbers_or_from_the_text() -> void:
	_show()
	assert_eq(_model.date(), {"season": "summer", "day": 5, "is_first": false})
	_snapshot({"season": "spring", "season_day": 12, "year": 1})
	assert_eq(_model.date(), {"season": "spring", "day": 12, "is_first": true})
	_snapshot({"season": "spring", "season_day": 1, "year": 2})
	assert_eq(_model.date(), {"season": "spring", "day": 1, "is_first": false})


func test_high_grass_grows_along_fences() -> void:
	var pen := {"id": "pen", "label": "", "x": 20.0, "z": 0.0, "radius": 4, "provides": []}
	_show([pen.merged({"building": "pen", "w": 6, "d": 5})])
	var beside: Array = _view._plants._beside.get("pen", [])
	assert_gt(beside.size(), 50)
	assert_true(beside.any(func(plant: Object) -> bool: return plant.kind == "tall_grass"))


func test_a_lamp_goes_out_slowly() -> void:
	var house := {"id": "home", "label": "", "x": 0.0, "z": 0.0, "radius": 4, "building": "house"}
	var home := {"place": "home", "beds": 4, "residents": [], "hearth": false}
	var night := {"time_text": "summer day 5, year 1, 23:00"}
	_show([house.merged({"provides": ["sleep"], "w": 6, "d": 5})])
	_snapshot(night.merged({"houses": [home.merged({"lamp": true})]}))
	var drawn := _view.place_shapes["home"] as PlacedModel
	drawn._fade.custom_step(PlacedModel.LAMP_FADES)
	assert_eq(drawn._lit, 1.0)
	_snapshot(night.merged({"houses": [home.merged({"lamp": false})]}))
	drawn._fade.custom_step(PlacedModel.LAMP_FADES / 2.0)
	assert_almost_eq(drawn._lit, 0.5, 0.01)
	drawn._fade.custom_step(PlacedModel.LAMP_FADES)
	assert_false(drawn._lamps[0].visible)


## How many of a kind are shown right now, out of all there are.
func _shown(kind: String) -> int:
	var found := 0
	for drawn: Array in _view._plants._drawn.values():
		for many: MultiMeshInstance3D in drawn:
			if many.get_meta("kind") == kind:
				found += many.multimesh.visible_instance_count
	return found


func test_ferns_and_roots_grow_at_trees() -> void:
	_show()
	var plants := _view._plants
	assert_between(plants.count("fern") + plants.count("fern_02"), 60, 240)
	assert_gt(plants.count("moss"), 10)
	for tree: Node3D in plants._drawn_trees.values():
		var names := tree.find_children("roots*", "Node3D", true, false)
		assert_gt(tree.get_child_count() + names.size(), 1, "it stands on its roots")
	for kind: String in ["grass_02", "daisies", "poppies", "buttercups", "cornflowers", "yarrow"]:
		assert_gt(plants.count(kind), 50, kind)


func test_a_wood_has_roots_where_its_trees_are() -> void:
	var wood := {"id": "wood", "label": "", "x": 25.0, "z": 0.0, "radius": 8, "provides": []}
	_show([wood.merged({"gather": "wood"})])
	var spots: Array = [[Vector2(25.0, 0.0), 0.3], [Vector2(28.0, 2.0), 0.15]]
	var found := _view._plants._under_trees("wood", spots)
	var roots := found.filter(func(plant: Object) -> bool: return plant.kind.begins_with("roots"))
	assert_eq(roots.size(), 2)
	assert_eq(roots[0].at, Vector2(25.0, 0.0))
	assert_almost_eq(roots[1].size, 0.5, 0.001, "thinner")
	var without_the_first := _view._plants._under_trees("wood", spots.slice(1))
	assert_eq(without_the_first[0].at, found[found.size() - without_the_first.size()].at)


func test_leaves_lie_in_autumn_and_branches_after_a_storm() -> void:
	_show()
	assert_eq(_shown("leaf_drift"), 0)
	assert_eq(_shown("fallen_branch"), 0)
	_snapshot({"time_text": "autumn day 5, year 1, 12:00"})
	assert_gt(_shown("leaf_drift"), 50)
	_snapshot({"weather": {"kind": "storm", "temperature": 12}})
	assert_gt(_shown("fallen_branch"), 5)
