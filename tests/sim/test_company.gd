extends "people_case.gd"
## How people stand with each other, and how they look up when he does something (#532).

const GestureLayer := preload("res://client/look/gesture_layer.gd")
const People := preload("res://client/look/people.gd")
const Company := preload("res://client/company.gd")
const Stances := preload("res://client/look/stances.gd")

const CLOSE := Vector3(9.0, 2.0, 6.0)


func before_each() -> void:
	super()
	_introduce()


func _look_from(at: Vector3) -> void:
	_view._camera.was_moved = true
	_view._camera.look_at_from_position(at, Vector3(9.0, 0.5, 0.0))


func _stance(id := "tom") -> String:
	var layer := Stances.layer_of(_person(id)._body)
	return "" if layer == null else layer.word


## What one can see them do with their body right now, or "".
func _gesture(id: String) -> String:
	var bones := People.skeleton(_person(id)._body)
	var layer := bones.get_node_or_null(GestureLayer.NAME) as GestureLayer
	var all: Dictionary = _person(id)._people.gestures.data
	var found := all.keys().filter(
		func(word: String) -> bool: return layer != null and is_same(all[word], layer._move)
	)
	return found[0] if not found.is_empty() else ""


## The sim has Tom and Ana 2.4 metres from each other.
func _two(tom: Dictionary, ana := {}, seconds := 4.0) -> void:
	_snapshot(tom, {"x": 10.4}.merged(ana, true))
	_view._process(0.0)
	_look_from(CLOSE)
	_wait(seconds)


func _beside(id: String, how: String) -> Dictionary:
	return {"beside": {"id": id, "how": how}}


func test_friends_step_closer_and_turn_to_each_other() -> void:
	_two(_beside("ana", "friend"), _beside("tom", "friend"))
	assert_between(_flat("tom").distance_to(_flat("ana")), 0.5, 1.1)
	for one: Array in [["tom", "ana"], ["ana", "tom"]]:
		assert_eq(_stance(one[0]), "friend")
		var way := _flat(one[1]) - _flat(one[0])
		var off := angle_difference(_view.bodies[one[0]].rotation.y, atan2(way.x, way.y))
		assert_lt(absf(off), deg_to_rad(30.0))
	var there := _flat("tom")
	_two(_beside("ana", "friend"), _beside("tom", "friend"), 1.0)
	assert_almost_eq(_flat("tom"), there, Vector2(0.01, 0.01), "they don't creep")


func test_rivals_keep_a_step_apart() -> void:
	_two(_beside("ana", "rival"), _beside("tom", "rival"))
	assert_gt(_flat("tom").distance_to(_flat("ana")), 1.2)
	assert_eq(_stance(), "rival")


func test_somebody_comforts_whoever_mourns() -> void:
	_two({"mourns": true, "doing": "think"}, _beside("tom", "comforts"))
	assert_eq(_stance("tom"), "grief")
	assert_eq(_stance("ana"), "comfort")
	assert_lt(_flat("tom").distance_to(_flat("ana")), 0.9)


func test_who_mourns_alone_does_so_too() -> void:
	_two({"mourns": true}, {}, 0.5)
	assert_eq(_stance(), "grief")
	assert_eq(_stance("ana"), "")


func test_two_who_talk_keep_a_metre_apart() -> void:
	for how: String in ["", "friend", "couple"]:
		var talks := {"doing": "talk"}
		_two(
			talks.merged({} if how.is_empty() else _beside("ana", how)),
			talks.merged({"x": 8.3}).merged({} if how.is_empty() else _beside("tom", how)),
			6.0
		)
		assert_almost_eq(_flat("tom").distance_to(_flat("ana")), 1.0, 0.03, how)
		for one: Array in [["tom", "ana"], ["ana", "tom"]]:
			var way := _flat(one[1]) - _flat(one[0])
			var off := angle_difference(_view.bodies[one[0]].rotation.y, atan2(way.x, way.y))
			assert_lt(absf(off), deg_to_rad(45.0), "they still look at each other")
	_two({"doing": "talk"}, {"doing": "talk", "x": 10.0}, 6.0)
	assert_almost_eq(_flat("tom").distance_to(_flat("ana")), 2.0, 0.03, "nobody comes closer")


func test_whoever_he_talks_to_turns_to_the_camera() -> void:
	_two({"doing": "talk"}, _beside("tom", "friend").merged({"doing": "talk"}))
	var talk := {"villager_id": "tom", "lines": [], "is_thinking": false}
	_model.chat = talk
	_two({"doing": "talk"}.merged(_beside("ana", "friend")), {"doing": "talk"})
	var out: Vector3 = _view._camera.global_position - _view.bodies["tom"].position
	var off := angle_difference(_view.bodies["tom"].rotation.y, atan2(out.x, out.z))
	assert_lt(absf(off), 0.1)
	_model.chat = talk.merged({"ended": "left"})
	_two({"doing": "talk"}.merged(_beside("ana", "friend")), {"doing": "talk"})
	off = angle_difference(_view.bodies["tom"].rotation.y, atan2(out.x, out.z))
	assert_gt(absf(off), 0.3, "and back to Ana")


func test_whoever_is_busy_stays_where_they_are() -> void:
	_two(_beside("ana", "friend").merged({"doing": "chop"}), _beside("tom", "friend"))
	assert_almost_eq(_flat("tom"), Vector2(8.0, 0.0), Vector2(0.01, 0.01))
	assert_almost_eq(_flat("ana"), Vector2(10.4, 0.0), Vector2(0.01, 0.01))
	assert_eq(_stance(), "", "too far away to look at each other")
	_two(
		_beside("ana", "friend").merged({"doing": "chop"}),
		{"x": 9.6}.merged(_beside("tom", "friend"))
	)
	assert_almost_eq(_flat("tom"), Vector2(8.0, 0.0), Vector2(0.01, 0.01))
	assert_eq(_stance(), "friend", "but now they do")


func test_it_ends_when_it_is_over() -> void:
	_two(_beside("ana", "friend"), _beside("tom", "friend"))
	_two({}, {}, 3.0)
	assert_eq(_stance(), "")
	assert_almost_eq(_flat("tom"), Vector2(8.0, 0.0), Vector2(0.01, 0.01), "back to their place")


func test_far_away_nobody_works_it_out() -> void:
	_two(_beside("ana", "friend"), _beside("tom", "friend"))
	_look_from(Vector3(9.0, 60.0, 60.0))
	_wait(0.2)
	assert_eq(_stance(), "")
	_look_from(CLOSE)
	_wait(0.2)
	assert_eq(_stance(), "friend")


func test_they_look_up_when_a_gift_falls() -> void:
	_two({"feels": "trust"}, {}, 0.5)
	assert_eq(_gesture("tom"), "")
	var gift := {"id": "gift-1", "item": "wood", "count": 5, "x": 6.0, "z": 3.0}
	_snapshot({"feels": "trust"}, {"x": 10.4}, {"gifts": [gift]})
	# Everybody notices it a little later or sooner.
	var waited := 0.0
	while _gesture("tom").is_empty() and waited < 1.5:
		_wait(0.1)
		waited += 0.1
	assert_eq(_gesture("tom"), "smile_up")
	assert_eq(_gesture("ana"), "", "she doesn't feel a lot about him")


func test_trust_and_fear_show_when_he_does_something_near() -> void:
	_two({"feels": "trust"}, {"feels": "fear"}, 0.5)
	_view.react_to(Vector3(40.0, 0.0, 0.0))
	assert_eq(_view._crowd._poses["tom"].reaction, "", "too far away")
	_view.react_to(Vector3(8.0, 0.0, 3.0))
	assert_eq(_view._crowd._poses["tom"].reaction, "smile_up")
	assert_eq(_view._crowd._poses["ana"].reaction, "flinch")
	_wait(1.2)
	assert_eq(_view._crowd._poses["tom"].reaction, "")
	assert_eq(_gesture("ana"), "flinch", "her hands are up")


func test_a_longer_gesture_begins_and_ends_as_fast() -> void:
	var short: Dictionary = _view._library.people().gestures.data["look_up"]
	var long := Company.lasting(short, 9.4)
	assert_eq(long["seconds"], 9.4)
	var before: Array = short["moments"]["neck"]
	var after: Array = long["moments"]["neck"]
	assert_almost_eq(after[1][0] * 9.4, before[1][0] * short["seconds"], 0.01, "the head goes up")
	var ends: float = (1.0 - before[-1][0]) * short["seconds"]
	assert_almost_eq((1.0 - after[-1][0]) * 9.4, ends, 0.01, "and down")
	for i in after.size() - 1:
		assert_lt(after[i][0], after[i + 1][0], "in the same order")
	assert_eq(Company.lasting(short, 1.0), short, "never shorter")
