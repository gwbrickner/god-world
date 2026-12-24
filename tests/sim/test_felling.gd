extends GutTest
## Trees of every age, and how one falls (#727).

const Felling := preload("res://client/look/felling.gd")
const ModelSet := preload("res://client/look/model_set.gd")
const Paints := preload("res://client/look/paints.gd")
const Palette := preload("res://client/look/palette.gd")
const Woods := preload("res://client/look/woods.gd")

const TURNS: Array[float] = [0.0, 1.0, 2.5, -2.0]

var _palette := Palette.new("summer")
var _models := ModelSet.new(Paints.new(_palette))


func _tree(model: String, size := 1.0, at := Vector3(3.0, 0.5, -2.0)) -> Node3D:
	return _models.place(add_child_autofree(Node3D.new()), model, at, 40.0, size)


func _fell(tree: Node3D, model: String, way := 0.0, height_at := Callable()) -> Felling:
	var felling := Felling.new(_palette, _models, tree, model, way, height_at)
	tree.get_parent().add_child(felling)
	return felling


func _top(tree: Node3D) -> Vector3:
	return tree.transform * Vector3(0.0, ModelSet.box(tree).end.y, 0.0)


func test_a_tree_grows_all_its_life_and_never_jumps() -> void:
	for kind: String in Woods.KINDS:
		var before := 0.0
		var seen := []
		for i in 401:
			var now := Woods.look(kind, i / 400.0)
			var box := ModelSet.box(_tree(now[0]))
			var high: float = box.end.y * now[1]
			assert_gt(high, before * 0.985, "%s at %d" % [now[0], i])
			if before > 0.35:
				assert_lt(high, before * 1.12, "%s at %d" % [now[0], i])
			before = high
			if now[0] not in seen:
				seen.append(now[0])
		assert_eq(seen.size(), Woods.AGES[kind].size(), kind)
		assert_almost_eq(Woods.look(kind, 1.0)[1] as float, 1.0, 0.001)


func test_every_tree_but_a_seedling_can_fall() -> void:
	for kind: String in Woods.KINDS:
		for stage: Array in Woods.AGES[kind]:
			assert_eq(Woods.can_fall(stage[0]), "seedling" not in stage[0], stage[0])


func test_it_falls_where_it_should_and_lies_on_the_ground() -> void:
	for model: String in Woods.CUTS:
		for way in TURNS:
			var tree := _tree(model)
			var before := tree.transform
			var felling := _fell(tree, model, way)
			assert_almost_eq(
				_top(tree).distance_to(before * Vector3(0, _top_of(tree), 0)), 0.0, 0.01
			)
			felling.stop_at(99.0)
			var lies := _top(tree) - before.origin
			assert_almost_eq(angle_difference(atan2(lies.x, lies.z), way), 0.0, 0.01, model)
			assert_between(
				lies.y, 0.1, _top_of(tree) * 0.4, "%s is down, and not in the ground" % model
			)
			felling.free()
			assert_eq(tree.transform, before, "the tree is as it was")


func _top_of(tree: Node3D) -> float:
	return ModelSet.box(tree).end.y


func test_it_only_goes_down_until_it_lands_and_then_comes_to_rest() -> void:
	var felling := _fell(_tree("tree"), "tree")
	var lands := (Felling.CREAKS + Felling.FALLS) * felling._slower
	var before := 0.0
	for i in 100:
		var lean := felling.lean_at(lands * i / 100.0)
		assert_gt(lean, before - 0.6, "it only trembles")
		before = lean
	for i in 40:
		var lean := felling.lean_at(lands + Felling.RESTS * i / 40.0)
		assert_between(lean, felling._rest - Felling.BOUNCES, felling._rest + 0.01)
	assert_almost_eq(felling.lean_at(felling.lasts()), felling._rest, 0.05)


func test_it_says_once_that_it_landed() -> void:
	var felling := _fell(_tree("tree_02"), "tree_02")
	watch_signals(felling)
	for i in 80:
		felling._process(0.1)
	assert_signal_emit_count(felling, "landed", 1)
	assert_false(felling._leaves.visible)
	for puff in felling._dust:
		assert_false(puff.visible)
	assert_false(felling.is_processing())


func test_one_that_fell_before_does_not_land_again() -> void:
	var felling := _fell(_tree("tree_02"), "tree_02")
	watch_signals(felling)
	felling.lie()
	assert_signal_not_emitted(felling, "landed")
	assert_almost_eq(felling.lean_at(felling._time), felling._rest, 0.05)


func test_its_trunk_goes_piece_by_piece() -> void:
	for model: String in Woods.CUTS:
		var tree := _tree(model)
		var felling := _fell(tree, model)
		felling.lie()
		felling.show_left(1.0)
		assert_true(tree.visible)
		assert_false(felling._trunk.visible)
		var seen := []
		for share: float in [0.99, 0.75, 0.5, 0.25, 0.01]:
			felling.show_left(share)
			assert_false(tree.visible)
			assert_true(felling._trunk.visible)
			seen.append(_logs(felling))
		assert_eq(seen, [4, 3, 2, 1, 1])
		felling.show_left(0.0)
		assert_false(felling._trunk.visible)
		assert_true(felling._stump.visible)


func _logs(felling: Felling) -> int:
	var logs := ModelSet.meshes(felling._trunk).filter(
		func(mesh: Node) -> bool: return (mesh as Node3D).visible and mesh.name.begins_with("log_")
	)
	return logs.size() / 3


func test_the_piece_at_the_stump_goes_last() -> void:
	var felling := _fell(_tree("tree"), "tree")
	felling.show_left(0.2)
	for mesh: MeshInstance3D in ModelSet.meshes(felling._trunk):
		assert_eq(mesh.visible, mesh.name.begins_with("log_4"))
		if mesh.visible:
			assert_lt(mesh.get_aabb().position.z, 1.0)


func test_on_a_slope_it_lies_on_the_slope() -> void:
	for falls: float in [-0.3, 0.3]:
		var ground := func(_x: float, z: float) -> float: return -falls * z
		var tree := _tree("tree", 1.0, Vector3(2.0, 0.0, 1.0))
		var felling := _fell(tree, "tree", 0.0, ground)
		felling.lie()
		var top := _top(tree)
		assert_between(top.y - ground.call(top.x, top.z), 0.1, 2.0)
		felling.show_left(0.5)
		var stump := felling._stump.position
		assert_almost_eq(stump.y, ground.call(stump.x, stump.z) as float, 0.001)
		var end := felling._trunk.transform * Vector3(0.0, 0.0, 4.0)
		assert_almost_eq(end.y, ground.call(end.x, end.z) as float, 0.05)


func test_it_falls_away_from_people_and_houses() -> void:
	var at := Vector2(5.0, 5.0)
	var house := [at + Vector2(0.0, 4.0), 2.5]
	var luck := RandomNumberGenerator.new()
	luck.seed = 1
	for i in 60:
		var people: Array[Vector2] = []
		for who in 2:
			people.append(at + Vector2.from_angle(luck.randf() * TAU) * 0.9)
		var way := Felling.way_for(at, 5.0, people, [house])
		var goes := Vector2(sin(way), cos(way))
		for who in people:
			var least := deg_to_rad(Felling.CLEAR_OF_PEOPLE) - TAU / Felling.WAYS
			assert_gt(absf(goes.angle_to(who - at)), least)
	var alone: Array[Vector2] = []
	var free_way := Felling.way_for(at, 5.0, alone, [house])
	var tip := at + Vector2(sin(free_way), cos(free_way)) * 5.0
	var near := Geometry2D.get_closest_point_to_segment(house[0], at, tip)
	assert_gt(near.distance_to(house[0]), 2.5)


func test_the_shaders_compile() -> void:
	for path: String in ["wood_face", "painted", "leaf"]:
		var shader: Shader = load("res://client/look/shaders/%s.gdshader" % path)
		assert_gt(shader.get_shader_uniform_list().size(), 0, path)
