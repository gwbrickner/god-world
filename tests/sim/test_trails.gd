extends GutTest
## People walk where others have walked (#605).

const Content := preload("res://content.gd")
const Ground := preload("res://ground.gd")
const NewWorld := preload("res://new_world.gd")
const Trails := preload("res://trails.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const FROM := Vector2(-20.0, 34.0)
const TO := Vector2(16.0, 34.0)

var _world: World


func before_each() -> void:
	var config := Content.load_object("config", "world").duplicate(true)
	config["weather"]["on"] = false
	_world = NewWorld.create(config)
	_world.ground.make(_world)
	for cell in Ground.COUNT:  # nothing there but grass
		_world.ground.heights[cell] = 200
		_world.ground.is_water[cell] = 0
		_world.ground.trodden[cell] = 0
	_world.ground.version = 1


func _tread(z: float, how_much: int) -> void:
	for x in range(-16, 13):
		_world.ground.trodden[Ground.cell_of(Vector2(x, z))] = how_much


func _length(path: PackedVector2Array) -> float:
	var sum := 0.0
	var at := FROM
	for point in path:
		sum += at.distance_to(point)
		at = point
	return sum


func _bend() -> PackedVector2Array:
	return Trails.bend(FROM, PackedVector2Array([TO]), _world)


func test_over_fresh_grass_the_way_is_straight() -> void:
	assert_eq(_bend(), PackedVector2Array([TO]))


func test_a_trail_close_by_is_worth_a_few_steps() -> void:
	_tread(37.0, 200)
	var path := _bend()
	assert_eq(path[-1], TO)
	assert_almost_eq(path[path.size() / 2].y, 37.0, 1.1, "on the trail")
	assert_almost_eq(path[0].y, 34.0, Trails.LANE + 0.01, "they get there softly")
	assert_lt(_length(path), FROM.distance_to(TO) * 1.05)


func test_a_trail_far_away_is_not() -> void:
	_tread(46.0, 255)
	assert_eq(_bend(), PackedVector2Array([TO]))


func test_no_way_gets_much_longer() -> void:
	seed(605)
	for i in 50:
		for cell in Ground.COUNT:
			_world.ground.trodden[cell] = randi() % 256
		assert_lte(_length(_bend()), FROM.distance_to(TO) * 1.12)


func test_nobody_bends_into_the_water_or_a_house() -> void:
	_tread(37.0, 255)
	for x in range(-16, 13):
		_world.ground.is_water[Ground.cell_of(Vector2(x, 37.0))] = 1
	for point in _bend():
		assert_lt(point.y, 36.0)
	for x in range(-16, 13):
		_world.ground.is_water[Ground.cell_of(Vector2(x, 37.0))] = 0
	var house: RefCounted = _world.spawn("place", "house")
	house.setup({"label": "", "x": -2.0, "z": 38.5, "radius": 3.0, "provides": []})
	var at := FROM
	for point in _bend():
		assert_true(_world.is_clear(at, point))
		at = point


func test_from_many_walks_one_trail() -> void:
	for i in 60:
		var from := FROM + Vector2(0.0, (i * 7) % 9 - 4.0)
		var path := Trails.bend(from, PackedVector2Array([TO]), _world)
		_world.ground.tread(from, path)
	var across := range(-6, 7).map(
		func(k: int) -> int:
			return _world.ground.trodden[Ground.cell_of(Vector2(0.0, 34.0 + k * 2.0))]
	)
	var worn: Array = across.filter(func(v: int) -> bool: return v > 60)
	assert_between(worn.size(), 1, 2, "one trail, 2 to 4 metres wide: %s" % [across])
