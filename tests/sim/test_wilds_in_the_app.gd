extends "people_case.gd"
## Trees, bushes and mushrooms that come up anywhere, as the app draws them (#727).

const Content := preload("res://content.gd")
const ManyParts := preload("res://client/many_parts.gd")
const Wilds := preload("res://client/wilds.gd")
const WildThings := preload("res://client/wild_things.gd")

const TREE_SIZES := ["seedling", "young", "grown", "tall"]
const KINDS := [
	{"id": "oak", "label": "oak", "sizes": TREE_SIZES},
	{"id": "berry_bush", "label": "berry bush", "sizes": ["bush"]},
	{"id": "logs", "label": "pile of logs", "sizes": ["pile"]},
	{"id": "stump", "label": "stump", "sizes": ["stump"]},
	{"id": "mushrooms", "label": "patch of mushrooms", "sizes": ["patch"]},
	{"id": "birch", "label": "birch", "sizes": TREE_SIZES},
	{"id": "reeds", "label": "clump of reeds", "sizes": ["clump"]},
]
const SHADOW_ONLY := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
const OAK := [0, 0, -10.0, -20.0, 3, 18]
const BUSH := [1, 1, 5.0, -20.0, 0, 5]

var _things: WildThings


func before_each() -> void:
	super()
	_things = _view._plants.wild_things
	_introduce()


func _tell(things: Array, gone := [], more := {}) -> void:
	var body := {"things": things}
	if not gone.is_empty():
		body["gone"] = gone
	_model.apply("wilds", body.merged(more), _tick)
	_view._process(0.02)
	_things.finish()


func _begin(things: Array) -> void:
	_snapshot({}, {}, {"season": "summer", "season_day": 5, "year": 1})
	_view._process(0.02)
	_tell(things, [], {"kinds": KINDS})


## How many of a model stand there, by the nearest version of it.
func _count(model: String) -> int:
	var found := 0
	for square: Array in _things._drawn.values():
		for many: MultiMeshInstance3D in square:
			var is_shadow := many.cast_shadow == SHADOW_ONLY
			if many.get_meta("model") == model and many.visibility_range_begin == 0.0:
				if is_shadow:
					continue
				found += many.multimesh.instance_count
	return found


func _all() -> int:
	var found := 0
	for thing: Wilds.Thing in _model.wilds.things.values():
		found += int(not _things.look_of(thing).is_empty())
	return found


func test_everything_stands_where_the_sim_has_it() -> void:
	_begin([OAK, BUSH])
	var look := _things.look_of(_model.wilds.things[0])
	assert_has(["tall_tree", "old_oak"], look[0])
	assert_eq(_count(look[0]), 1)
	var bush := _things.look_of(_model.wilds.things[1])
	assert_eq(_count(bush[0]), 1)
	for number: int in _model.wilds.things:  # without a screen nobody can ask what's drawn
		var thing := _model.wilds.things[number]
		var at := _things._place_of(thing, 1.0).origin
		assert_eq(Vector2(at.x, at.z), thing.at)


func test_every_kind_in_the_content_has_a_look() -> void:
	_begin([OAK])
	for kind: Dictionary in Content.load_all("wilds"):
		for size: Dictionary in kind["sizes"]:
			var thing := Wilds.Thing.new()
			thing.kind = kind["id"]
			thing.size = size["id"]
			for number in 20:
				thing.number = number
				var look := _things.look_of(thing)
				assert_eq(look.size(), 2, kind["id"])
				assert_true(_view._library.model_set().has_model(look[0]), look[0])


func test_a_tree_grows_with_its_size() -> void:
	var last := 0.0
	_begin([OAK])
	for size in 4:
		_tell([[0, 0, -10.0, -20.0, size, 4]])
		var look := _things.look_of(_model.wilds.things[0])
		var high: float = _things._many.high(look[0]) * look[1]
		assert_gt(high, last + 0.3)
		last = high
		assert_eq(_things._square_of.size(), 1, "the same one")


func test_a_bush_is_picked_piece_by_piece() -> void:
	_begin([BUSH])
	var many := _things._many
	var model: String = _things.look_of(_model.wilds.things[1])[0]
	assert_gt(many.pieces(model), 3)
	var corners := []
	for left: int in [5, 3, 0]:
		_tell([[1, 1, 5.0, -20.0, 0, left]])
		assert_eq(_count(model), 1, "the bush itself stays")
		var mesh: Mesh = (
			many
			. draw(model, ceili(left / 5.0 * many.pieces(model)), [Transform3D.IDENTITY])[0]
			. multimesh
			. mesh
		)
		corners.append(mesh.get_faces().size())
	assert_gt(corners[0], corners[1])
	assert_gt(corners[1], corners[2])
	_tell([], [{"number": 1, "why": "withered"}])
	assert_eq(_count(model), 0)


func test_parts_in_one_mesh_are_all_there() -> void:
	_begin([BUSH])
	var models := _view._library.model_set()
	var faces := 0
	for part: String in ["body_lod0", "goods_1_lod0", "goods_2_lod0"]:
		faces += models.shared_mesh("wild_berries", "", part).get_faces().size()
	var levels := ManyParts.new(models)._levels("wild_berries", 2)
	var one: Mesh = levels[0][0]
	assert_eq(one.get_faces().size(), faces)
	for i in one.get_surface_count():
		assert_not_null(one.surface_get_material(i), "and painted")
	assert_eq(levels[0][1], 0.0)
	for i in range(1, levels.size()):
		assert_eq(levels[i][1], levels[i - 1][2], "no gap between the levels of detail")


func test_a_felled_tree_falls_and_is_carried_off() -> void:
	_begin([OAK, BUSH])
	var logs := [7, 2, -10.0, -20.0, 0, 18]
	var stump := [8, 3, -10.0, -20.0, 0, 0]
	_view._camera.position = Vector3(0.0, 5.0, 0.0)
	_tell([logs, stump], [{"number": 0, "why": "felled", "by": "tom"}])
	assert_eq(_things._lying.size(), 1)
	assert_eq(_count("tall_tree") + _count("old_oak"), 0, "it's not standing as well")
	assert_eq(_count("felled") + _count("stump"), 0, "and there aren't two trunks")
	var lying: WildThings.Lying = _things._lying[0]
	assert_false(lying.felling._has_landed)
	assert_true(lying.tree.visible)
	_tell([[7, 2, -10.0, -20.0, 0, 9]])
	assert_false(lying.tree.visible, "its branches are off")
	assert_true(lying.felling._trunk.visible)
	_tell([], [{"number": 7, "why": "picked", "by": "tom"}])
	assert_false(lying.felling._trunk.visible)
	assert_true(lying.felling._stump.visible)
	_tell([], [{"number": 8, "why": "withered"}])
	assert_eq(_things._lying.size(), 0)


func test_whoever_comes_later_sees_the_logs_and_the_stump() -> void:
	_begin([[7, 2, -10.0, -20.0, 0, 9], [8, 3, -10.0, -20.0, 0, 0]])
	assert_eq(_count("felled"), 1)
	assert_eq(_count("stump"), 1)
	assert_eq(_things._lying.size(), 0)


func test_it_does_not_fall_on_anybody() -> void:
	_begin([OAK])
	_snapshot({"x": -10.0, "z": -18.5, "doing": "chop"}, {"x": -8.8, "z": -20.0})
	_wait(0.5)
	var logs := [[7, 2, -10.0, -20.0, 0, 18], [8, 3, -10.0, -20.0, 0, 0]]
	_tell(logs, [{"number": 0, "why": "felled", "by": "tom"}])
	var way: float = _things._lying[0].felling._way
	for id: String in ["tom", "ana"]:
		var off := _flat(id) - Vector2(-10.0, -20.0)
		assert_gt(absf(angle_difference(way, atan2(off.x, off.y))), deg_to_rad(45.0), id)


func test_what_goes_away_otherwise_just_goes() -> void:
	_begin([OAK, BUSH])
	_tell([], [{"number": 0, "why": "cleared"}, {"number": 1, "why": "picked"}])
	assert_eq(_things._lying.size(), 0)
	assert_eq(_things._square_of.size(), 0)


func test_only_its_own_square_is_drawn_again() -> void:
	_begin([OAK, [2, 0, 40.0, 30.0, 2, 10]])
	var before := _things._drawn.duplicate()
	_tell([[2, 0, 40.0, 30.0, 3, 18]])
	assert_eq(_things._drawn[Vector2i(-1, -2)], before[Vector2i(-1, -2)])
	assert_ne(_things._drawn[Vector2i(2, 1)], before[Vector2i(2, 1)])


func test_hundreds_of_them_are_a_few_draws() -> void:
	var many := []
	for i in 400:
		var at := Vector2.from_angle(i * 2.4) * sqrt(i / 400.0) * 40.0
		many.append([i, [0, 5][i % 2], at.x, at.y, i % 4, 4])
	_begin(many)
	assert_eq(_things._square_of.size(), _all())
	var nodes := 0
	for square: Array in _things._drawn.values():
		nodes += square.size()
	assert_lt(nodes, 900)
	gut.p("400 trees are %d nodes" % nodes)
	var before := 0
	for number: int in [3, 7]:  # the first one has models to load
		var at: Array = many[number].slice(2, 4)
		var logs := [[900 + number, 2] + at + [0, 18], [950 + number, 3] + at + [0, 0]]
		var gone := [{"number": number, "why": "felled"}, {"number": number + 1, "why": "cleared"}]
		_model.apply("wilds", {"things": logs, "gone": gone}, _tick)
		before = Time.get_ticks_usec()
		_things.go(_model, Vector3.ZERO, {}, _view.place_shapes)
		_things.finish()
		var took := (Time.get_ticks_usec() - before) / 1000.0
		gut.p("felling one of them takes %.1f ms" % took)
	before = Time.get_ticks_usec()
	_things.thing_on_line(Vector3(0.0, 5.0, 0.0), Vector3(0.1, -0.2, -1.0).normalized())
	gut.p("looking under the mouse takes %.2f ms" % ((Time.get_ticks_usec() - before) / 1000.0))
	assert_eq(_things._lying.size(), 2)


func test_the_shadow_close_by_is_the_simpler_models() -> void:
	_begin([OAK])
	var model: String = _things.look_of(_model.wilds.things[0])[0]
	var drawn := _things._many.draw(model, 0, [Transform3D.IDENTITY])
	assert_eq(drawn.size(), 4)
	var faces := drawn.map(
		func(many: MultiMeshInstance3D) -> int: return many.multimesh.mesh.get_faces().size() / 3
	)
	assert_eq(drawn[0].cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	assert_eq(drawn[3].cast_shadow, SHADOW_ONLY)
	assert_eq(faces[3], faces[1])
	assert_lt(faces[3] * 3, faces[0])
	for many: MultiMeshInstance3D in drawn:
		many.free()


func test_the_apps_own_trees_make_way() -> void:
	_snapshot({}, {}, {"season": "summer", "season_day": 5, "year": 1})
	_view._process(0.02)
	_view._plants.finish()
	assert_gt(_view._plants.count("tree"), 10, "with an older sim they're there")
	_begin([OAK, [2, 0, 40.0, 30.0, 0, 0]])
	_view._plants.finish()
	assert_eq(_view._plants.count("tree"), 0)
	assert_eq(_view._plants.trees_at(), [Vector2(-10.0, -20.0)] as Array[Vector2], "no seedling")
	_view._process(0.02)
	assert_true(_view._crowd.solids.holds(Vector2(-10.0, -20.0)), "nobody walks through it")
	assert_false(_view._crowd.solids.holds(Vector2(40.0, 30.0)))


func test_whoever_chops_stands_at_the_tree_and_faces_it() -> void:
	_begin([OAK, BUSH])
	for minute in 7:  # they come from the well
		_snapshot(
			{"x": -8.7, "z": -20.0, "doing": "chop"}, {"x": 6.0, "z": -20.8, "doing": "gather"}
		)
		_wait(5.0)
	var tree := _model.wilds.things[0]
	var away: float = _person().away("chop") + Wilds.thickness(tree)
	assert_almost_eq(_flat().distance_to(tree.at), away, 0.05)
	assert_true(_looks_at("tom", tree.at))
	assert_eq(_person().word(), "chop")
	assert_true(_looks_at("ana", Vector2(5.0, -20.0)))


func test_a_name_only_under_the_mouse() -> void:
	_begin([OAK, BUSH])
	assert_false(_things._label.visible)
	var from := Vector3(5.0, 6.0, -10.0)
	assert_eq(_things.thing_on_line(from, from.direction_to(Vector3(5.0, 0.2, -20.0))).number, 1)
	assert_null(_things.thing_on_line(from, from.direction_to(Vector3(0.0, 0.0, -20.0))))
	_view._camera.position = from
	_view._camera.look_at(Vector3(5.0, 0.2, -20.0))
	_things.point_at(_view._camera.unproject_position(Vector3(5.0, 0.2, -20.0)), _view._camera)
	assert_true(_things._label.visible)
	assert_eq(_things._label.text, "Berry bush")
	_things.point_at(Vector2.INF, _view._camera)
	assert_false(_things._label.visible)


func test_another_server_begins_from_nothing() -> void:
	_begin([OAK, BUSH])
	_model.apply("welcome", {"world_id": "w2", "time_text": "", "speed": SPEED}, 0)
	assert_eq(_model.wilds.things.size(), 0)
	_view._process(0.02)
	assert_eq(_things._drawn.size(), 0)


func test_it_waits_while_the_plants_are_thought_of_on_the_side() -> void:
	_begin([OAK])
	var plants := _view._plants
	plants._has_wilds = false
	plants.start(_view._library, "another", 60.0)
	assert_gte(plants._thinking, 0)
	plants.go_wild(_model, _view._camera, {}, {})
	assert_false(plants._has_wilds, "or the app crashes")
	plants._wait_for_thinking()
	plants.go_wild(_model, _view._camera, {}, {})
	assert_false(plants._has_wilds, "there's no map of the ground yet")
	plants.grow({}, [] as Array[Rect2])
	plants.finish()
	plants.go_wild(_model, _view._camera, {}, {})
	assert_true(plants._has_wilds)
	plants.finish()
	assert_eq(plants.count("tree"), 0)
