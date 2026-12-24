extends "people_case.gd"
## His own lightning in the app (#725).

const Bolt := preload("res://client/look/bolt.gd")
const HisLightning := preload("res://client/his_lightning.gd")

const FAST := {"speed": {"mode": "fast", "until_tick": null, "until_text": null}}
const LOOKS := {"tom": {"body": "adult"}, "ana": {"body": "adult"}}

var _lightning: HisLightning


func before_each() -> void:
	super()
	_lightning = _view._anger.lightning
	_introduce(LOOKS)
	_model.people = {"tom": {"name": "Tom", "family": "t", "died": null}}


## Tom is at 8, 0, and Ana some metres from him.
func _minute(more := {}, tom := {}) -> void:
	_snapshot(tom, {"x": 12.0, "z": 2.0}, more)
	_view._process(0.0)


func _strikes(x: float, z: float, tick := _tick) -> void:
	var entry := {"tick": tick, "kind": "punished", "text": "", "villager_ids": ["tom"]}
	entry.merge({"cause": "god", "look": "lightning", "x": x, "z": z})
	_model.apply("happenings", {"happenings": [entry]}, _tick)
	_view._process(0.0)


func _bolts() -> Array:
	return _lightning.get_children().filter(
		func(child: Node) -> bool: return child is Bolt and not child.is_queued_for_deletion()
	)


## The bolt goes by real frames, which a test doesn't have.
func _let_it_strike() -> void:
	for i in 12:
		for bolt: Bolt in _bolts():
			bolt._process(0.05)
		_wait(0.05)


func test_a_sign_strikes_beside_them_and_they_flinch() -> void:
	_minute()
	_strikes(10.0, 0.0)
	assert_eq(_bolts().size(), 1)
	assert_almost_eq(_bolts()[0].position.x, 10.0, 0.01)
	assert_eq(_view._crowd._poses["tom"].reaction, "", "not before it hits")
	_let_it_strike()
	assert_gt(_view._crowd._poses["tom"].looks_for, 0.0)
	assert_eq(_view._crowd._poses["tom"].looks_at, Vector2(10.0, 0.0))
	assert_true(_view.bodies["tom"].visible)
	_minute()
	assert_eq(_bolts().size(), 1, "one, and not again with the next minute")


func test_whoever_fears_him_ducks() -> void:
	_minute({}, {"feels": "fear"})
	_view._crowd.flinch_at(Vector3(9.0, 0.0, 0.0), 25.0)
	assert_eq(_view._crowd._poses["tom"].reaction, "duck")
	assert_eq(_view._crowd._poses["ana"].reaction, "flinch")
	_minute()
	_wait(3.0)
	_view._crowd.flinch_at(Vector3(90.0, 0.0, 0.0), 25.0)
	assert_eq(_view._crowd._poses["ana"].reaction, "", "too far away")


func test_a_sign_is_never_on_them_where_the_app_has_them() -> void:
	_minute()
	_strikes(8.1, 0.0)
	assert_gt(Vector2(_bolts()[0].position.x, _bolts()[0].position.z).distance_to(_flat()), 1.8)


func test_whoever_dies_of_it_is_there_until_the_light() -> void:
	_minute()
	var tom := _person()
	_model.people["tom"]["died"] = {"date": "", "cause": "struck"}
	_tick += 1
	var ana := {"id": "ana", "x": 12.0, "z": 2.0, "activity": "", "needs": {}}
	var body := {"time_text": "", "speed": SPEED, "villagers": [ana]}
	_model.apply("snapshot", body, _tick)
	_strikes(8.0, 0.0)
	assert_true(is_instance_valid(tom) and tom.visible, "gone from the snapshot, but still seen")
	assert_almost_eq(_bolts()[0].position.x, tom.position.x, 0.01, "it hits them")
	_let_it_strike()
	_wait(0.3)
	await get_tree().process_frame
	assert_false(is_instance_valid(tom), "and then they're gone")


func test_other_deaths_and_older_sims_change_nothing() -> void:
	_minute()
	_model.people["tom"]["died"] = {"date": "", "cause": "old_age"}
	_tick += 1
	_model.apply("snapshot", {"time_text": "", "speed": SPEED, "villagers": []}, _tick)
	_view._process(0.0)
	assert_eq(_lightning._held.size(), 0)
	var entry := {"tick": _tick, "kind": "punished", "text": "", "villager_ids": [], "x": 1.0}
	_model.apply("happenings", {"happenings": [entry.merged({"z": 1.0, "cause": "god"})]}, _tick)
	_view._process(0.0)
	assert_eq(_bolts().size(), 0, "without `look` there's nothing to see")


func test_in_fast_speed_only_the_mark_in_the_grass() -> void:
	_minute(FAST)
	_strikes(10.0, 0.0)
	assert_eq(_bolts().size(), 0)
	assert_eq(_view._library.materials()._scorches.size(), 1)
	assert_eq(_lightning.scorched.size(), 1)


func test_not_twice_after_connecting_again() -> void:
	_minute()
	_strikes(10.0, 0.0)
	var when := _tick
	var hello := {"world_id": _model.world_id, "time_text": "", "speed": SPEED}
	_model.apply("welcome", hello, 0)
	_introduce(LOOKS)
	_minute()
	_strikes(10.0, 0.0, when)
	assert_eq(_bolts().size(), 1, "the first one goes on")


func test_the_mark_is_gone_after_a_day() -> void:
	_minute()
	_strikes(10.0, 0.0)
	var scorches := func() -> Array: return _view._library.materials()._scorches
	assert_almost_eq(scorches.call()[0].w, 1.0, 0.01)
	_tick += 1100
	_minute()
	assert_between(scorches.call()[0].w, 0.05, 0.8)
	_tick += 400
	_minute()
	assert_eq(scorches.call().size(), 0)
	assert_eq(_lightning.scorched.size(), 0, "the grass grows again")


func test_the_camera_shakes_a_little_when_it_is_near() -> void:
	_minute()
	_view._camera.position = Vector3(12.0, 3.0, 6.0)
	_strikes(10.0, 0.0)
	_let_it_strike()
	var most := 0.0
	for i in 20:
		_wait(0.034)
		most = maxf(most, absf(_view._camera.v_offset))
	assert_between(most, 0.0, 0.12)
	_wait(1.0)
	assert_eq(_view._camera.v_offset, 0.0)
