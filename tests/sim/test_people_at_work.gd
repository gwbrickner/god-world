extends "people_case.gd"
## Where the PC app's villagers stand, what they turn to, and what happens when something is a
## little off (#382).


func _bushes() -> Array:
	return [
		{"id": "berry_bushes", "label": "", "x": 0, "z": -20, "radius": 3, "provides": []},
	]


func test_they_step_up_to_what_they_work_at() -> void:
	_introduce({}, _bushes())
	var at := {"x": 0.0, "z": -16.5, "place": "berry_bushes", "doing": "gather"}
	_snapshot(at, at.merged({"x": 1.4}, true))
	_wait(3.0)
	var spots := (_view.place_shapes["berry_bushes"] as Object).work_spots() as Array
	for id: String in ["tom", "ana"]:
		var near: Array = spots.filter(
			func(spot: Transform3D) -> bool:
				return Vector2(spot.origin.x, spot.origin.z).distance_to(_flat(id)) < 0.01
		)
		assert_eq(near.size(), 1, "at one of the spots the model marks")
		var ahead: Vector3 = near[0].origin + near[0].basis.z
		assert_true(_looks_at(id, Vector2(ahead.x, ahead.z)))
	assert_gt(_flat("tom").distance_to(_flat("ana")), 1.0, "not both at the same one")
	assert_eq(_person().word(), "gather")
	var feet := _view.bodies["tom"].position
	assert_eq(_model.villager_on_line(feet + Vector3.UP * 20.0, Vector3.DOWN), "tom")

	_snapshot({"x": 0.0, "z": -10.0, "doing": "walk"}, at.merged({"x": 1.4}, true))
	_wait(5.0)
	assert_almost_eq(_flat("tom"), Vector2(0.0, -10.0), Vector2(0.01, 0.01), "and back again")


func test_without_a_free_spot_they_stand_at_the_edge() -> void:
	var house := {"id": "h", "label": "", "x": 0, "z": -20, "radius": 4, "provides": []}
	house.merge({"building": "house", "w": 6, "d": 5})
	_introduce({}, [house])
	_snapshot({"x": 0.0, "z": -15.5, "place": "h", "doing": "build"})
	_wait(3.0)
	var away: float = _view._library.people().moves.data["build"]["away"]
	assert_almost_eq(_flat("tom").y, -17.5 + away, 0.05)
	assert_true(_looks_at("tom", Vector2(0.0, -20.0)))


func test_two_who_talk_look_at_each_other() -> void:
	_introduce()
	_snapshot({"doing": "talk"}, {"x": 9.5, "z": 1.0, "doing": "talk"})
	_wait(1.5)
	assert_true(_looks_at("tom", _flat("ana")))
	assert_true(_looks_at("ana", _flat("tom")))


## The artist's gestures aren't there yet, so a made-up one stands in for them.
func _teach(gesture: String) -> void:
	_snapshot({})
	_wait(0.1)
	var data := _view._library.people().moves.data
	data[gesture] = data["talk"].duplicate()


func test_a_gesture_is_played_once() -> void:
	_introduce()
	_teach("wave")
	_snapshot({"doing": "think", "gesture": "wave"})
	_wait(0.5)
	assert_eq(_person().word(), "wave")
	_snapshot({"doing": "think", "gesture": "wave"})
	_wait(4.0)
	assert_eq(_person().word(), "think", "the sim still sends it")
	_snapshot({"doing": "think"})
	_wait(0.1)
	_snapshot({"doing": "think", "gesture": "wave"})
	_wait(0.1)
	assert_eq(_person().word(), "wave", "another one")
	_snapshot({"x": 9.0, "doing": "walk", "gesture": "wave"})
	_wait(0.1)
	assert_eq(_person().word(), "walk", "cut off")


func test_a_gesture_waits_for_free_hands_and_standing_feet() -> void:
	_introduce()
	_teach("wave")
	for busy: Dictionary in [{"doing": "sit"}, {"doing": "carry", "carrying": "wood"}]:
		_snapshot(busy)
		_wait(1.0)
		var word := _person().word()
		_snapshot(busy.merged({"gesture": "wave"}))
		_wait(0.5)
		assert_eq(_person().word(), word)
		_snapshot({"doing": "think", "gesture": "wave"})
		_wait(0.2)
		assert_eq(_person().word(), "wave")
		_snapshot({})
		_wait(0.2)


func test_a_gesture_for_two_ends_when_one_of_them_leaves() -> void:
	_introduce()
	_teach("hug")
	_snapshot({"doing": "talk", "gesture": "hug"}, {"x": 9.0, "doing": "talk", "gesture": "hug"})
	_wait(1.0)
	assert_eq([_person().word(), _person("ana").word()], ["hug", "hug"])
	_snapshot({"doing": "talk", "gesture": "hug"}, {"x": 20.0, "doing": "walk", "gesture": "hug"})
	_wait(0.3)
	assert_eq([_person().word(), _person("ana").word()], ["talk", "walk"])


func test_every_movement_can_be_cut_off_by_every_other_one() -> void:
	_introduce({"tom": {"skin": 1, "hair": 1, "body": "adult"}})
	_model.apply("ground", _slope(), 0)
	_snapshot({})
	_wait(0.1)
	var words: Array = _view._library.people().moves.data.keys()
	for from: String in words:
		for to: String in words:
			for word: String in [from, to]:
				_snapshot({"doing": word})
				_wait(0.12)
	assert_true(_person()._bones.get_bone_pose(0).is_finite())


## 20 degrees up along x.
func _slope() -> Dictionary:
	var heights := range(3600).map(func(i: int) -> int: return roundi((i % 60) * 72.8))
	return {"size": 60, "cell": 2.0, "heights": heights, "trodden": [], "water": []}


func test_feet_find_the_ground_again_after_a_seat() -> void:
	_introduce({"tom": {"skin": 1, "hair": 1, "body": "adult"}})
	_model.apply("ground", _slope(), 0)
	_view._camera.look_at_from_position(Vector3(8, 20, 10), Vector3(8, 14, 0))
	var feet: SkeletonModifier3D = null
	for word: String in ["think", "sit", "think"]:
		_snapshot({"doing": word})
		_wait(1.0)
		feet = _person()._bones.get_node("Feet")
		assert_eq(feet.active, word == "think", word)
	assert_almost_eq(_view.bodies["tom"].position.y, _model.hills.height_at(8.0, 0.0), 0.001)


func test_people_far_away_cost_less() -> void:
	_introduce()
	_snapshot({"doing": "think"})
	_wait(1.0)
	var person := _person()
	for case: Array in [[12.0, 8, true], [40.0, 4, true], [80.0, 2, false]]:
		var moved := 0
		for i in 8:
			var before := person._player.current_animation_position
			person.advance(0.01, case[0])
			moved += int(person._player.current_animation_position != before)
		assert_eq(moved, case[1], "%s metres away" % case[0])
		var casts: bool = person._meshes[0].cast_shadow != 0
		assert_eq(casts, case[2])
	var before := person._player.current_animation_position
	person.advance(0.5, INF)
	assert_eq(person._player.current_animation_position, before, "behind the camera")
