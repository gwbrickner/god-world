extends "people_case.gd"
## Nobody walks through the well, a bench, a barrel or a trunk (#726).

const Solids := preload("res://client/solids.gd")

const FAST := {"mode": "fast", "until_tick": null, "until_text": null}
const WELL := {"id": "well", "label": "", "x": 0.0, "z": 0.0, "radius": 1.5, "provides": []}
const EVENING := "summer day 5, year 1, 19:30"

var _ids := []


## Seven of them, as in his picture.
func before_each() -> void:
	super()
	var who := []
	_ids = range(7).map(func(i: int) -> String: return "v%d" % i)
	for id: String in _ids:
		who.append({"id": id, "name": id, "family": id, "looks": {"body": "adult"}})
		_model.people[id] = {"id": id, "name": id, "family": id, "age": 30, "partner": null}
		_model.people[id]["parents"] = []
	var house := {"label": "", "z": 0.0, "radius": 4.0, "provides": [], "building": "house"}
	house.merge({"w": 6, "d": 5})
	var places := [WELL]
	for i in 3:
		places.append(house.merged({"id": "h%d" % i, "x": 26.0 + i * 10.0}))
	_model.apply("world_static", {"island_radius": 60.0, "places": places, "villagers": who}, 0)


## `turns` is where each stands around the well, in radians. Friends are next to each other in the
## list, wherever they stand.
func _around_the_well(turns: Array, more := {}, how := "friend", doing := "talk") -> void:
	_tick += 1
	var villagers := []
	for i in 7:
		var at := Vector2.from_angle(turns[i]) * 2.04
		var one := {"id": _ids[i], "x": at.x, "z": at.y, "activity": "", "needs": {}}
		one.merge({"place": "well", "doing": doing})
		if not how.is_empty() and i < 6:
			one["beside"] = {"id": _ids[i + 1 if i % 2 == 0 else i - 1], "how": how}
		villagers.append(one)
	var body := {"time_text": EVENING, "speed": SPEED, "villagers": villagers}
	body["weather"] = {"kind": "rain"}
	_model.apply("snapshot", body.merged(more, true), _tick)


## How close anybody came to the middle of the well meanwhile.
func _watch_the_well(seconds: float) -> float:
	var closest := INF
	for i in roundi(seconds * 30.0):
		_wait(1.0 / 30.0)
		for id: String in _ids:
			closest = minf(closest, _flat(id).length())
	return closest


func _turned(by: float) -> Array:
	return range(7).map(func(i: int) -> float: return i * TAU / 7.0 + by * i)


func test_nobody_walks_through_the_well() -> void:
	var edge := 0.98
	_around_the_well(_turned(0.0))
	_wait(1.0)
	var ways := {
		"the sim has them somewhere else around it": [_turned(2.1), {}, ""],
		"friends from both sides step together": [_turned(2.7), {}, "friend"],
		"the bench": [_turned(0.4), {"weather": {"kind": "clear"}}, "couple"],
	}
	for what: String in ways:
		var closest := INF
		for minute in 5:
			_around_the_well(ways[what][0], ways[what][1], ways[what][2])
			closest = minf(closest, _watch_the_well(5.0))
		assert_gt(closest, edge, what)
	for stop in 4:
		_around_the_well(_turned(stop * 1.3), {"speed": FAST})
		_watch_the_well(0.3)
		_around_the_well(_turned(stop * 2.9 + 1.0))
		assert_gt(_watch_the_well(6.0), edge, "after fast speed")


func test_they_get_where_they_want_to_be() -> void:
	_around_the_well(_turned(0.0), {}, "")
	_wait(1.0)
	for minute in 6:
		_around_the_well(_turned(2.1), {}, "", "")
		_wait(5.0)
	for i in 7:
		var wanted := Vector2.from_angle(_turned(2.1)[i]) * 2.04
		assert_almost_eq(_flat(_ids[i]), wanted, Vector2(0.05, 0.05))


func test_a_step_goes_around_the_edge() -> void:
	var solids := Solids.new()
	solids.set_all([[Vector2.ZERO, 1.0]])
	for start: Vector2 in [Vector2(-3.0, 0.0), Vector2(-3.0, 0.4), Vector2(0.3, 3.0)]:
		var at := start
		var goal := -start
		var steps := 0
		while at.distance_to(goal) > 0.01 and steps < 400:
			var now := solids.step(at, at.move_toward(goal, 0.04), goal)
			assert_lt(now.distance_to(at), 0.07, "no jump")
			assert_gt(now.length(), 1.14)
			at = now
			steps += 1
		assert_lt(steps, 260, "and not all the way round, from %s" % start)


func test_a_leap_only_never_ends_inside() -> void:
	var solids := Solids.new()
	solids.set_all([[Vector2(5.0, 5.0), 0.4]])
	var there := solids.step(Vector2(0.0, 0.0), Vector2(5.1, 5.0), Vector2(20.0, 20.0))
	assert_almost_eq(there.distance_to(Vector2(5.0, 5.0)), 0.55, 0.001)
	var far := solids.step(Vector2.ZERO, Vector2(10.0, 10.0), Vector2(20.0, 0.0))
	assert_eq(far, Vector2(10.0, 10.0))


func test_whoever_sits_down_on_a_bench_may() -> void:
	var solids := Solids.new()
	solids.set_all([[Vector2(5.0, 5.0), 0.36]])
	var seat := Vector2(5.0, 5.06)
	assert_eq(solids.step(Vector2(5.0, 5.6), Vector2(5.0, 5.3), seat), Vector2(5.0, 5.3))


func test_the_washing_on_the_square_comes_in_too() -> void:
	_around_the_well(_turned(0.0), {"weather": {"kind": "clear"}})
	_view._process(0.1)
	_around_the_well(_turned(0.0), {"weather": {"kind": "clear"}})
	_view._process(0.1)
	var square: Node3D = _view._surroundings.square
	var clothes := square.find_children("cloth*_lod0", "MeshInstance3D", true, false)
	var hangs := func() -> Array:
		return clothes.filter(func(mesh: MeshInstance3D) -> bool: return mesh.visible)
	assert_gt(hangs.call().size(), 0, "there's a line on this square")
	_around_the_well(_turned(0.0))
	_view._process(0.1)
	assert_eq(hangs.call().size(), 0, "it rains")


func test_friends_never_meet_inside_the_well() -> void:
	for turn: float in [0.0, 1.0, 2.0]:
		var turns := _turned(0.0)
		turns[0] = turn
		turns[1] = turn + 1.95  # 3.4 m from each other, and the well is right between them
		for minute in 5:
			_around_the_well(turns)
			_wait(4.0)
		for id: String in ["v0", "v1"]:
			assert_gt(_flat(id).length(), 1.1, id)
