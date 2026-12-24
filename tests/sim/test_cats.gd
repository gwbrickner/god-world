extends "people_case.gd"
## The cats at a store (#630).

const Beast := preload("res://client/beast.gd")
const Cats := preload("res://client/cats.gd")

const NOON := "summer day 5, year 1, 12:00"
const NIGHT := "summer day 5, year 1, 23:00"
const FRAME := 1.0 / 20.0

var _cats: Cats


func before_each() -> void:
	super()
	var store := {"id": "store_1", "label": "", "x": 0.0, "z": -20.0, "radius": 4.0}
	store.merge({"building": "storehouse", "w": 6, "d": 5, "provides": []})
	_introduce({}, [store])
	_cats = _view._creatures.cats


func _store(cats: int, time := NOON, more := {}) -> void:
	var body := {"stores": {"store_1": {"food": 5}}, "time_text": time}
	if cats > 0:
		body["cats"] = {"store_1": cats}
	_snapshot({}, {}, body.merged(more, true))
	_view._process(0.0)


func _go(seconds: float) -> void:
	for i in ceili(seconds / FRAME):
		_cats.go(FRAME, _model, _view._camera, _view._creatures._animals, _view.place_shapes)


func _walls() -> Rect2:
	var shape: Node3D = _view.place_shapes["store_1"]
	var box: AABB = shape.transform * shape.walls()
	return Rect2(box.position.x, box.position.z, box.size.x, box.size.z)


func test_as_many_as_live_there_and_no_other() -> void:
	_store(2)
	_store(2)
	assert_eq(_cats.beasts.size(), 2)
	_store(9)
	assert_eq(_cats.beasts.size(), Cats.MOST)
	_store(0)
	assert_eq(_cats.beasts.size(), 0, "an older sim, or a store without any")


func test_by_day_one_lies_on_a_crate_and_none_on_a_barrel() -> void:
	_store(2)  # its yard is only laid out in the first frame
	_store(2)
	var perches := Cats._find_perches(_view.place_shapes["store_1"])
	assert_gt(perches.size(), 0, "a store has some")
	for thing: Node3D in _view.place_shapes["store_1"].get_node("Yard").get_children():
		var is_there := perches.any(
			func(one: Array) -> bool:
				var at: Vector3 = _view.place_shapes["store_1"].transform * thing.position
				return one[0].distance_to(Vector2(at.x, at.z)) < 0.01
		)
		assert_eq(
			is_there, thing.get_meta("kind", "") in ["crate", "crate_02"], "rain water in others"
		)
	_tick += Cats.STAYS
	_store(2)
	_go(40.0)
	var cat: Beast = _cats.beasts["store_1/0"]
	var on := perches.filter(func(one: Array) -> bool: return one[0].distance_to(cat.at) < 0.05)
	assert_eq(on.size(), 1)
	assert_almost_eq(cat.feet().y - _model.hills.height_at(cat.at.x, cat.at.y), on[0][1], 0.05)
	assert_has(Cats.RESTS, cat.word())


func test_at_night_they_go_round_the_store_and_never_through_it() -> void:
	_store(3, NIGHT)
	_store(3, NIGHT)
	var walls := _walls()
	var last := {}
	var walked := 0.0
	for minute in 40:
		_store(3, NIGHT)
		for i in 60:
			_go(FRAME)
			for id: String in _cats.beasts:
				var cat: Beast = _cats.beasts[id]
				if walls.has_point(cat.at):
					fail_test("%s is in the wall at %s" % [id, cat.at])
				var far: float = cat.at.distance_to(last.get(id, cat.at))
				if far > (Cats.AT_NIGHT + 0.05) * FRAME:
					fail_test("%s jumped %.2f m" % [id, far])
				walked += far
				last[id] = cat.at
	assert_gt(walked, 20.0)


func test_a_hop_is_no_jump() -> void:
	_store(1)
	_store(1)
	var perches := Cats._find_perches(_view.place_shapes["store_1"])
	var at: Vector2 = perches[0][0]
	var last := Cats._height_at(at.x, at.y, perches, _model)
	assert_almost_eq(last - _model.hills.height_at(at.x, at.y), perches[0][1], 0.01)
	for i in 40:
		var out := at + Vector2(0.0, -1.0) * i * Cats.BY_DAY * FRAME
		var now := Cats._height_at(out.x, out.y, perches, _model)
		assert_lt(absf(now - last), 0.13)
		last = now


func test_the_way_around_takes_the_shorter_side() -> void:
	var corners: Array[Vector2] = [Vector2(0, 0), Vector2(4, 0), Vector2(4, 4), Vector2(0, 4)]
	var way := Cats.way_around(corners, Vector2(3, 0), Vector2(4, 1))
	assert_eq(way, [Vector2(3, 0), Vector2(4, 0), Vector2(4, 1)] as Array[Vector2])
	way = Cats.way_around(corners, Vector2(1, 0), Vector2(0, 1))
	assert_eq(way, [Vector2(1, 0), Vector2(0, 0), Vector2(0, 1)] as Array[Vector2])
	way = Cats.way_around(corners, Vector2(1, 0), Vector2(3, 0))
	assert_eq(way, [Vector2(1, 0), Vector2(3, 0)] as Array[Vector2])


func test_in_fast_speed_they_stay_where_they_are() -> void:
	_store(2)
	_store(2)
	var before := _cats.beasts.values().map(func(cat: Beast) -> Vector2: return cat.at)
	_tick += 700
	_store(2, NIGHT, {"speed": {"mode": "fast", "until_tick": null, "until_text": null}})
	_go(3.0)
	assert_eq(_cats.beasts.values().map(func(cat: Beast) -> Vector2: return cat.at), before)


func test_by_day_the_others_rest_close_to_the_wall_and_beside_everything() -> void:
	_store(4)
	_store(4)
	var walls := _walls()
	var shape: Node3D = _view.place_shapes["store_1"]
	for day_part in 12:
		_tick += Cats.STAYS
		_store(4)
		for i in 1200:
			_go(FRAME)
			for cat: Beast in _cats.beasts.values():
				if walls.has_point(cat.at):
					fail_test("in the wall at %s" % cat.at)
		for id: String in ["store_1/1", "store_1/3"]:
			var at := _cats.beasts[id].at
			assert_true(_cats.beasts[id].is_there())
			var near := at.clamp(walls.position, walls.end)
			assert_between(at.distance_to(near), 0.45, 0.75, "the corner is a little farther")
			for thing: Node3D in shape.get_node("Yard").get_children():
				var there := shape.transform * thing.position
				assert_gt(at.distance_to(Vector2(there.x, there.z)), Cats.APART - 0.03)


func test_in_the_rain_they_are_inside() -> void:
	_store(2)
	for kind: String in ["rain", "storm"]:
		_store(2, NOON, {"weather": {"kind": kind}})
		assert_eq(_cats.beasts.size(), 0, kind)
		_store(2, NOON, {"weather": {"kind": "snow"}})
		assert_eq(_cats.beasts.size(), 2)
