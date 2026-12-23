extends "people_case.gd"
## Two old friends on the bench by the well in the evening (#532).

const WELL := {"id": "well", "label": "", "x": 0.0, "z": 0.0, "radius": 2.0, "provides": []}
const EVENING := "summer day 5, year 1, 20:00"
const AGES := {"tom": 70, "ana": 66, "ben": 30, "ida": 28}
const PAIRS := {"tom": "ana", "ana": "tom", "ben": "ida", "ida": "ben"}


func before_each() -> void:
	super()
	var house := {"id": "h", "label": "", "x": 30.0, "z": 0.0, "radius": 4.0, "provides": []}
	var who := []
	for id: String in AGES:
		who.append({"id": id, "name": id.capitalize(), "family": id})
		_model.people[id] = {"name": id, "family": id, "age": AGES[id], "partner": null}
	var places := [WELL, house.merged({"building": "house", "w": 6, "d": 5})]
	_model.apply("world_static", {"island_radius": 60.0, "places": places, "villagers": who}, 0)


## Everybody at the well with their friend. `changes` are for one of them: id -> fields.
func _at_the_well(changes := {}, more := {}, gone := []) -> void:
	_tick += 1
	var villagers := []
	for id: String in AGES:
		if id in gone:
			continue
		var i := AGES.keys().find(id)
		var one := {"id": id, "x": -2.4 + i * 1.6, "z": 3.0, "activity": "", "needs": {}}
		one.merge({"place": "well", "doing": "talk"})
		if PAIRS[id] not in gone:
			one["beside"] = {"id": PAIRS[id], "how": "friend"}
		villagers.append(one.merged(changes.get(id, {}), true))
	var body := {"time_text": EVENING, "speed": SPEED, "villagers": villagers}
	_model.apply("snapshot", body.merged(more, true), _tick)
	_view._process(0.02)


## Who has the first bench.
func _first() -> Array:
	return [] if _view._bench._pairs.is_empty() else _view._bench._pairs[0]


func _who_sits() -> Array:
	return AGES.keys().filter(func(id: String) -> bool: return _person(id).word() == "sit")


func test_the_oldest_pair_sits_down_side_by_side() -> void:
	_at_the_well()
	_at_the_well()
	assert_eq(_first(), ["ana", "tom"])
	_wait(25.0)
	assert_eq(_who_sits(), ["tom", "ana"], "only one pair at a time")
	assert_almost_eq(_flat("tom").distance_to(_flat("ana")), 0.8, 0.05)
	var turned := absf(
		angle_difference(_view.bodies["tom"].rotation.y, _view.bodies["ana"].rotation.y)
	)
	assert_almost_eq(turned, 0.6, 0.05, "a little to each other")
	var up: float = _view.bodies["tom"].position.y - _model.hills.height_at(_flat().x, _flat().y)
	assert_almost_eq(up, 0.42, 0.05)


func test_they_walk_there_and_never_jump() -> void:
	_at_the_well()
	_at_the_well()
	var last := _flat("tom")
	for i in 200:
		_wait(1.0 / 30.0)
		assert_lt(_flat("tom").distance_to(last), 0.2)
		last = _flat("tom")


func test_not_by_day_and_not_in_a_storm_or_at_a_festival() -> void:
	_at_the_well()
	for more: Dictionary in [
		{"time_text": "summer day 5, year 1, 15:00"},
		{"weather": {"kind": "storm"}},
		{"festival": {"until_tick": 99}},
	]:
		_at_the_well()
		assert_eq(_first().size(), 2)
		_at_the_well({}, more)
		assert_eq(_first(), [], str(more))


func test_they_get_up_when_one_goes_and_the_next_ones_may_sit() -> void:
	_at_the_well()
	_at_the_well()
	_wait(1.0)
	_at_the_well({}, {}, ["ana"])
	assert_eq(_first(), ["ben", "ida"])
	assert_false("tom" in _view._crowd._on_bench)


func test_a_pair_keeps_the_bench_as_long_as_it_stays() -> void:
	var talk_to_nobody := {"tom": {"beside": {}}, "ana": {"beside": {}}}
	_at_the_well(talk_to_nobody)
	_at_the_well(talk_to_nobody)
	assert_eq(_first(), ["ben", "ida"])
	_at_the_well()
	assert_eq(_first(), ["ben", "ida"], "nobody chases them away")


func test_the_next_pair_takes_the_second_bench() -> void:
	_at_the_well()
	_at_the_well()
	var second: Node3D = _view._library.model_set().place(
		_view._surroundings.square, "bench", Vector3(0.0, 0.0, 9.0)
	)
	_view._bench.go(_model, _view._crowd, _view._surroundings.square)
	assert_eq(_view._bench._pairs, [["ana", "tom"], ["ben", "ida"]])
	assert_eq(_view._crowd._on_bench.size(), 4)
	var at := Vector2(second.global_position.x, second.global_position.z)
	assert_lt(_view._crowd._on_bench["ben"].at.distance_to(at), 1.0)
	_at_the_well({}, {}, ["ana"])
	assert_eq(_view._bench._pairs, [[], ["ben", "ida"]], "they don't move over")


func test_who_is_busy_does_not_sit() -> void:
	var busy := {"tom": {"carrying": "wood"}, "ben": {"doing": "chop"}}
	_at_the_well(busy)
	_at_the_well(busy)
	assert_eq(_first(), [])
	var rivals := {"tom": {"beside": {"id": "ana", "how": "rival"}}, "ida": {"place": "food_store"}}
	_at_the_well(rivals)
	assert_eq(_first(), [])


func test_nobody_sits_on_a_bench_that_is_put_away() -> void:
	_at_the_well()
	_at_the_well()
	assert_not_null(_view._bench._benches.front())
	for group: Node3D in _view._surroundings.square.get_children():
		group.visible = false
	_view._bench.go(_model, _view._crowd, _view._surroundings.square)
	assert_eq(_first(), [])
	assert_eq(_view._crowd._on_bench.size(), 0)
	_view._bench.go(_model, _view._crowd, null)
	assert_eq(_first(), [], "nor where there's none")
