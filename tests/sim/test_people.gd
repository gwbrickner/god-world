extends "people_case.gd"
## The PC app's villagers (#382): what they look like, which movement they're in, and what they
## hold.

const Looks := preload("res://client/looks.gd")
const ModelLibrary := preload("res://client/model_library.gd")


func test_people_look_the_way_the_sim_says() -> void:
	_introduce(
		{
			"tom": {"skin": 3, "hair": 2, "body": "adult"},
			"ana": {"skin": 1, "hair": 4, "body": "elder"}
		}
	)
	_snapshot({"trade": "woodcutter"}, {"trade": "healer"})
	_wait(0.1)
	var tom := _person().who
	assert_eq([tom["size"], tom["skin"], tom["hair_colour"]], ["adult", 3, "hair_2"])
	assert_true(_person().is_showing("cap") and _person().is_showing("straps"))
	assert_eq(_person("ana").who["hair_colour"], "hair_elder", "grey, whatever it was")
	assert_ne(tom["family"], _person("ana").who["family"])
	assert_ne(tom["family"], tom["top"], "their family has to stand out")


func test_an_older_sim_sends_no_looks() -> void:
	_introduce()
	_snapshot({}, {})
	_snapshot({}, {"x": 5.0})
	_wait(0.1)
	var before := _person().who
	assert_eq(before["size"], "adult")
	var again := Looks.of("tom", _model, 1, _view._library.people().data["colours"])
	assert_eq(again, before, "always the same")
	var ages := {3: "small_child", 6: "child", 15: "child", 16: "adult", 59: "adult", 60: "elder"}
	for age: int in ages:
		_model.people = {"tom": {"age": age}}
		assert_eq(
			Looks.of("tom", _model, 0, _view._library.people().data["colours"])["size"], ages[age]
		)


func test_an_unknown_body_and_trade_are_an_adult_in_plain_clothes() -> void:
	_introduce({"tom": {"skin": 3, "hair": 2, "body": "giant"}})
	_snapshot({"trade": "astronaut", "doing": "walk"})
	_wait(0.1)
	assert_eq(_person().who["size"], "adult")
	assert_true(_person().is_showing("body"))


func test_nobody_is_made_again_without_a_reason() -> void:
	var looks := {"skin": 3, "hair": 2, "body": "child"}
	_introduce({"tom": looks})
	_snapshot({})
	_wait(0.1)
	var before := _person()
	_introduce({"tom": looks.duplicate()})  # as after every birth
	_snapshot({"doing": "play"})
	_wait(0.1)
	assert_eq(_person(), before)
	looks["body"] = "adult"
	_introduce({"tom": looks})
	_wait(0.1)
	assert_ne(_person(), before)
	assert_eq(_person().who["size"], "adult")


func test_without_the_kit_they_are_capsules() -> void:
	_view.use_models(ModelLibrary.new(""))
	_introduce()
	_snapshot({"doing": "chop", "carrying": "wood", "gesture": "wave"})
	_wait(0.2)
	assert_null(_person())
	assert_almost_eq(_view.bodies["tom"].position.y, ViewModel.HEIGHT / 2.0, 0.001)
	_view.use_models(ModelLibrary.new())
	_wait(0.1)
	assert_not_null(_person())


func test_they_walk_while_they_get_ahead_and_then_do_what_the_sim_says() -> void:
	_introduce({"tom": {"skin": 3, "hair": 2, "body": "adult"}})
	_snapshot({"doing": "walk"})
	_wait(1.0)
	assert_eq(_person().word(), "stand", "nobody walks on the spot")
	_snapshot({"x": 10.0, "doing": "chop"})
	_wait(0.5)
	assert_eq(_person().word(), "walk", "they aren't there yet")
	assert_false(_person().is_showing("axe"))
	assert_true(_looks_at("tom", Vector2(20.0, 0.0)))
	_wait(2.0)
	assert_eq(_person().word(), "chop")
	assert_true(_person().is_showing("axe"))
	_snapshot({"x": 10.0, "doing": "think"})
	_wait(0.1)
	assert_eq(_person().word(), "think")
	assert_false(_person().is_showing("axe"), "gone when it's over")


func test_an_older_sim_says_no_doing() -> void:
	_introduce()
	_snapshot({})
	_wait(1.0)
	assert_eq(_person().word(), "stand")
	_snapshot({"x": 10.0})
	_wait(0.3)
	assert_eq(_person().word(), "walk")
	_wait(3.0)
	assert_eq(_person().word(), "stand")


func test_a_word_without_a_movement_is_a_quiet_stand() -> void:
	_introduce()
	_snapshot({"doing": "juggle", "gesture": "moonwalk"})
	_wait(0.5)
	assert_eq(_person().word(), "stand")


func test_what_they_carry_is_in_their_arms_and_nothing_else() -> void:
	_introduce({"tom": {"skin": 3, "hair": 2, "body": "adult"}})
	_snapshot({"doing": "carry", "carrying": "wood", "trade": "woodcutter"})
	_wait(1.0)
	assert_eq(_person().word(), "hold_still", "they wait with it")
	for item: String in ["wood", "stone", "clay", "fibre", "ore", "tool", "food", "lamp_oil"]:
		var x := 8.0 if _model.villagers["tom"].to.x > 9.0 else 10.0
		for spot: float in [18.0 - x, x]:  # picked up here, and then on the way
			_snapshot({"x": spot, "doing": "carry", "carrying": item, "trade": "woodcutter"})
			_wait(0.5)
		assert_eq([_person().word(), _person().item()], ["carry", item])
		assert_not_null(_person()._hook, item)
		assert_false(_person().is_showing("logs") or _person().is_showing("axe"))
		_wait(3.0)
	_snapshot({"x": 8.0, "doing": "chop", "carrying": "wood", "trade": "woodcutter"})
	_wait(4.0)
	assert_eq(_person().item(), "", "never two things at once")
	assert_null(_person()._hook)
	assert_true(_person().is_showing("axe"))


func test_the_old_keep_the_hat_of_their_trade_but_not_its_tool() -> void:
	_introduce({"tom": {"body": "elder"}, "ana": {"body": "adult"}})
	_snapshot({"trade": "fisher", "doing": "walk"}, {"trade": "fisher", "doing": "walk"})
	_wait(0.1)
	for i in 3:
		var there := {"trade": "fisher", "doing": "walk", "x": 9.0 + i, "z": 5.0}
		_snapshot(there, there.merged({"z": -5.0}, true))
		_wait(0.3)
	var people: Object = _person()._people
	var trade: Dictionary = people.data["trades"]["fisher"]
	var old := _person()._parts_for("walk")
	assert_has(old, trade["hat"])
	assert_has(old, "stick")
	assert_does_not_have(old, trade["tool"])
	assert_has(_person("ana")._parts_for("walk"), trade["tool"], "whoever still works has it")
	for word: String in people.moves.data:
		if people.moves.data[word].get("with", "") != trade["tool"]:
			assert_does_not_have(_person()._parts_for(word), trade["tool"], word)


func test_nobody_is_drawn_who_is_inside() -> void:
	_introduce()
	_snapshot({"inside": true, "place": "house"})
	_wait(0.1)
	assert_false(_person().visible)
	var above := Vector3(8.0, 20.0, 0.0)
	assert_eq(_model.villager_on_line(above, Vector3.DOWN), "", "or clicked on")
	_snapshot({})
	_wait(0.1)
	assert_true(_person().visible)
	assert_eq(_model.villager_on_line(above, Vector3.DOWN), "tom")


func test_steps_match_the_speed_and_never_blur() -> void:
	_introduce({"tom": {"skin": 3, "hair": 2, "body": "adult"}})
	var x := 0.0
	var scales := []
	for metres: float in [0.27, 0.54, 15.0]:
		for i in 2:
			x += metres
			_snapshot({"x": x, "doing": "walk"})
			_wait(1.0)
		x += metres
		_snapshot({"x": x, "doing": "walk"})
		_wait(0.5)
		scales.append(_person()._player.speed_scale)
	assert_almost_eq(scales[0], 0.5, 0.1)
	assert_almost_eq(scales[1], 1.0, 0.1)
	assert_eq(scales[2], 2.0, "in fast time feet slide instead")


func test_a_long_tool_is_carried_level() -> void:
	_introduce({"tom": {"skin": 3, "hair": 2, "body": "adult"}})
	var leans := []
	var x := 0.0
	for trade: String in ["woodcutter", "scholar"]:
		for i in 2:
			x += 0.54
			_snapshot({"x": x, "doing": "walk", "trade": trade})
			_wait(1.0)
		x += 0.54
		_snapshot({"x": x, "doing": "walk", "trade": trade})
		_wait(0.5)
		var bones := _person()._bones
		var hand := bones.find_bone("wrist_right")
		var turned := bones.get_bone_global_pose(hand).basis
		turned = turned * bones.get_bone_global_rest(hand).basis.inverse()
		leans.append(rad_to_deg((turned * Vector3.UP).angle_to(Vector3.UP)))
	assert_almost_eq(leans[0], 75.0, 3.0, "an axe stays out of the clothes")
	assert_almost_eq(leans[1], 0.0, 3.0, "nothing to hold")


func test_a_crowd_is_not_in_step() -> void:
	_introduce({}, [])
	_snapshot({}, {"x": 5.0})
	_wait(0.5)
	_snapshot({"x": 9.0}, {"x": 6.0})
	_wait(0.3)
	var places := ["tom", "ana"].map(
		func(id: String) -> float: return _person(id)._player.current_animation_position
	)
	assert_gt(absf(places[0] - places[1]), 0.05)


func test_water_comes_home_in_a_bucket() -> void:
	_introduce({"tom": {"skin": 3, "hair": 2, "body": "adult"}})
	_snapshot({"doing": "fetch_water"})
	_wait(1.0)
	_snapshot({"x": 14.0, "doing": "carry"})
	_wait(0.5)
	assert_true(_person().is_showing("bucket"))
	_snapshot({"x": 14.0, "doing": "think"})
	_wait(12.0)
	assert_false(_person().is_showing("bucket"))
	_snapshot({"x": 8.0, "doing": "carry", "trade": "woodcutter"})
	_wait(0.5)
	assert_false(_person().is_showing("bucket"))


func test_the_line_hangs_from_the_rod_only_while_they_fish() -> void:
	_introduce({"tom": {"skin": 3, "hair": 2, "body": "adult"}})
	_snapshot({"doing": "fish", "trade": "fisher"})
	_wait(0.5)
	assert_true(_person().is_showing("rod") and _person().is_showing("rod_line"))
	_snapshot({"x": 14.0, "doing": "walk", "trade": "fisher"})
	_wait(0.5)
	assert_true(_person().is_showing("rod"))
	assert_false(_person().is_showing("rod_line"), "it would drag along the ground")


func test_the_sims_own_walks() -> void:
	_introduce()
	_snapshot({})
	_wait(0.1)
	var x := 8.0
	for word: String in ["limp", "walk_cane", "walk_tired", "walk_grumpy", "walk_backwards"]:
		x += 3.0
		_snapshot({"x": x, "doing": word})
		_wait(0.5)
		assert_eq(_person().word(), word if word != "walk_backwards" else "walk")
	_wait(20.0)
	assert_eq(_person().word(), "stand")


func test_nobody_has_more_parts_than_they_need() -> void:
	_introduce({"tom": {"skin": 3, "hair": 2, "body": "adult"}})
	_snapshot({"doing": "think", "trade": "woodcutter"})
	_wait(0.2)
	var parts := func() -> Array:
		var names := {}
		for mesh: MeshInstance3D in _person()._bones.find_children(
			"*", "MeshInstance3D", false, false
		):
			names[mesh.name.left(-5)] = true
		return names.keys()
	assert_false("pick" in parts.call())
	var few: int = parts.call().size()
	_snapshot({"doing": "dig", "trade": "woodcutter"})
	_wait(0.2)
	assert_true(_person().is_showing("pick"))
	assert_eq(parts.call().size(), few + 1)
	var body: MeshInstance3D
	var pick: MeshInstance3D
	for mesh: MeshInstance3D in _person()._meshes:
		body = mesh if mesh.name == "body_lod1" else body
		pick = mesh if mesh.name == "pick_lod1" else pick
	assert_eq(pick.visibility_range_end, body.visibility_range_end)
	var own: Variant = body.get_instance_shader_parameter("own")
	assert_eq(pick.get_instance_shader_parameter("own"), own, "with their own colours")
	assert_not_null(pick.get_node(pick.skeleton) as Skeleton3D, "and it moves with them")
	_snapshot({"doing": "dig", "trade": "woodcutter"})
	_wait(0.2)
	_snapshot({"doing": "think", "trade": "woodcutter"})
	_wait(0.2)
	assert_false(_person().is_showing("pick"))
	assert_eq(parts.call().size(), few + 1, "kept for the next time")
