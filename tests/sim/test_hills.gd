extends GutTest
## The ground as the app draws it, from the sim's heights (#383).

const Hills := preload("res://client/hills.gd")


func test_the_drawn_ground_is_where_things_stand() -> void:
	var hills := Hills.new()
	var bumpy := _ground()
	bumpy["heights"] = range(3600).map(func(i: int) -> int: return i * 7919 % 400)
	hills.apply(bumpy, 60.0)
	var faces := hills.mesh().get_faces()
	for i in range(0, faces.size(), 3 * 97):
		var middle := (faces[i] + faces[i + 1] + faces[i + 2]) / 3.0
		assert_almost_eq(hills.height_at(middle.x, middle.z), middle.y, 0.002)


## water.gdshader works out the same two triangles from the picture of the heights, to tell the
## ground from what stands on it.
func test_the_picture_of_the_heights_is_split_as_the_sea_expects() -> void:
	var hills := Hills.new()
	var bumpy := _ground()
	bumpy["heights"] = range(3600).map(func(i: int) -> int: return i * 7919 % 400)
	hills.apply(bumpy, 60.0)
	var picture := hills.picture()
	var points := picture.get_width()
	for i in range(0, (points - 1) * (points - 1), 101):
		var point := Vector2i(i % (points - 1), i / (points - 1))
		var right := picture.get_pixelv(point + Vector2i(1, 0)).r
		var below := picture.get_pixelv(point + Vector2i(0, 1)).r
		var at := (Vector2(point) + Vector2(0.5, 0.5)) / (points - 1.0) - Vector2(0.5, 0.5)
		at *= hills.reach()
		assert_almost_eq(hills.height_at(at.x, at.y), (right + below) / 2.0, 0.002)


func test_a_path_that_gets_more_worn_does_not_draw_the_ground_again() -> void:
	var hills := Hills.new()
	hills.apply(_ground(), 60.0)
	var drawn := hills.version
	hills.apply({"changed": [[1800, _ground()["heights"][1800], 90, false]]}, 60.0)
	assert_eq(hills.version, drawn)
	assert_eq(hills.settled, 0)
	hills.apply({"changed": [[1800, 390, 90, false]]}, 60.0)
	assert_eq(hills.version, drawn, "also a new height is no reason for a new mesh")
	assert_eq(hills.settled, 1)


func test_a_hill_rises_softly_and_only_where_it_does() -> void:
	var hills := Hills.new()
	hills.apply(_ground(), 60.0)
	var at := Vector2(1.0, 1.0)  # in the middle of cell 30 * 60 + 30
	var from := hills.height_at(at.x, at.y)
	var beside := hills.height_at(9.0, 1.0)
	hills.apply({"changed": [[1830, 900, 0, false]]}, 60.0, 5.0)
	assert_eq(hills.height_at(at.x, at.y), from, "not at once")
	assert_true(hills.moving.has_point(at))
	assert_lt(hills.moving.get_area(), 40.0)
	var last := from
	for i in 5:
		assert_true(hills.go(1.0))
		assert_almost_eq(hills.height_at(at.x, at.y) - last, (9.0 - from) / 5.0, 0.01)
		last = hills.height_at(at.x, at.y)
	assert_almost_eq(last, 9.0, 0.001)
	assert_eq(hills.height_at(9.0, 1.0), beside)
	assert_false(hills.go(1.0), "it rests")
	assert_eq(hills.settled, 1)


func test_new_heights_on_the_way_go_on_from_there() -> void:
	var hills := Hills.new()
	hills.apply(_ground(), 60.0)
	hills.apply({"changed": [[1830, 900, 0, false]]}, 60.0, 5.0)
	hills.go(2.5)
	var half := hills.height_at(1.0, 1.0)
	hills.apply({"changed": [[1830, 1000, 0, false], [1831, 1000, 0, false]]}, 60.0, 5.0)
	assert_eq(hills.height_at(1.0, 1.0), half, "no jump")
	hills.go(5.0)
	assert_almost_eq(hills.height_at(1.0, 1.0), 10.0, 0.001)
	assert_almost_eq(hills.height_at(3.0, 1.0), 10.0, 0.001)


## How far out the ground dips under the sea, that way.
func _waterline(hills: Hills, way: Vector2, from: float) -> float:
	var out := from
	while hills.height_at(way.x * out, way.y * out) > Hills.SEA_LEVEL and out < 100.0:
		out += 0.05
	return out


func test_the_coast_has_no_teeth() -> void:
	var hills := Hills.new()
	var bumpy := _ground()
	for i in 3600:
		var at := Vector2(i % 60 - 29.5, i / 60 - 29.5) * 2.0
		bumpy["heights"][i] = -100 if at.length() >= 60.0 else i * 7919 % 60
	hills.apply(bumpy, 60.0)
	for i in 180:
		var out := _waterline(hills, Vector2.from_angle(TAU * i / 180.0), 50.0)
		assert_almost_eq(out, 63.0, 0.15)
	assert_almost_eq(hills.height_at(500.0, 0.0), -1.5, 1.1, "sea all around")
	assert_lt(hills.height_at(500.0, 0.0), Hills.SEA_LEVEL)


func test_a_bay_brings_the_sea_to_a_place() -> void:
	var hills := Hills.new()
	hills.apply(_ground(), 60.0)
	var before := hills.height_at(-20.0, 0.0)
	var bay := Hills.Bay.new()
	bay.at = Vector2(0.0, 52.0)
	bay.out = Vector2.DOWN  # toward +z
	bay.line = -0.85
	bay.half = 2.6
	bay.inland = 1.9
	hills.set_bays([bay] as Array[Hills.Bay])
	assert_almost_eq(_waterline(hills, Vector2.DOWN, 50.5), 51.15, 0.6)
	assert_almost_eq(hills.height_at(0.0, 50.5), Hills.SEA_LEVEL + 0.05, 0.05)
	for out in range(53, 70):
		assert_lt(hills.height_at(0.0, out), Hills.SEA_LEVEL, "the sea goes on")
	assert_almost_eq(hills.height_at(20.0, 52.0), 7.9, 0.01, "hills beside it stay")
	assert_almost_eq(hills.height_at(-20.0, 0.0), before, 0.001)


func _stream() -> Array:
	return range(5).map(func(i: int) -> int: return 30 * 60 + 25 + i)  # along x, from -9 to -1


func test_a_stream_has_a_bed_that_people_stand_in() -> void:
	var plain := Hills.new()
	plain.apply(_ground(), 60.0)
	var hills := Hills.new()
	hills.apply(_ground().merged({"water": _stream(), "streams": _stream()}, true), 60.0)
	assert_eq(hills.stream_cells.size(), 5)
	assert_eq(hills.flooded(), [] as Array[Vector2])
	var line: PackedVector3Array = hills.streams.lines[0].points
	var middle := line[line.size() / 2]
	var bed := hills.height_at(middle.x, middle.z)
	assert_lt(bed, plain.height_at(middle.x, middle.z) - 0.15)
	assert_lt(bed, middle.y, "under the water")
	assert_true(hills.is_wet(Vector2(middle.x, middle.z)))
	assert_false(hills.is_wet(Vector2(20.0, 20.0)))
	assert_true(hills.has_stream_in(Rect2(-6.0, 0.0, 2.0, 2.0)), "no bench there")
	assert_false(hills.has_stream_in(Rect2(-6.0, 10.0, 2.0, 2.0)))
	assert_almost_eq(hills.height_at(20.0, 20.0), plain.height_at(20.0, 20.0), 0.0001)


func test_a_new_stream_digs_its_bed_softly_and_leaves_none_behind() -> void:
	var hills := Hills.new()
	hills.apply(_ground(), 60.0)
	var was := hills.height_at(-5.0, 1.0)
	var heights: Array = _ground()["heights"]
	var changed := _stream().map(func(i: int) -> Array: return [i, heights[i], 0, true])
	hills.apply({"changed": changed, "streams": _stream()}, 60.0, 5.0)
	assert_eq(hills.height_at(-5.0, 1.0), was, "not at once")
	var line: PackedVector3Array = hills.streams.lines[0].points
	var middle := line[line.size() / 2]
	assert_true(hills.moving.has_point(Vector2(middle.x, middle.z)))
	hills.go(5.0)
	assert_lt(hills.height_at(middle.x, middle.z), middle.y)
	var dry := _stream().map(func(i: int) -> Array: return [i, heights[i], 0, false])
	hills.apply({"changed": dry}, 60.0)
	assert_null(hills.streams)
	assert_almost_eq(hills.height_at(-5.0, 1.0), was, 0.0001)


func test_a_flood_digs_nothing_and_the_sea_is_no_flood() -> void:
	var hills := Hills.new()
	hills.apply(_ground().merged({"water": [0, 1830]}, true), 60.0)
	assert_eq(hills.flooded(), [Vector2(1.0, 1.0)] as Array[Vector2])
	assert_true(hills.is_wet(Vector2(1.5, 0.5)))
	assert_null(hills.streams)
	var version := hills.water_version
	hills.apply({"changed": [[1830, _ground()["heights"][1830], 0, false]]}, 60.0)
	assert_eq(hills.flooded(), [] as Array[Vector2])
	assert_gt(hills.water_version, version)
	assert_eq(hills.settled, 0, "the land hasn't moved")


## A message with hills that go up by 10 cm for each metre along x.
func _ground() -> Dictionary:
	var heights := range(3600).map(func(i: int) -> int: return (i % 60) * 20)
	return {"size": 60, "cell": 2.0, "heights": heights, "trodden": [], "water": []}


## How much higher the highest point under a building is than the lowest one, in metres.
func _tilt(hills: Hills, under: Rect2) -> float:
	var heights := []
	for i in 21 * 21:
		var at := under.position + under.size * Vector2(i % 21, i / 21) / 20.0
		heights.append(hills.height_at(at.x, at.y))
	return heights.max() - heights.min()


func _steep() -> Dictionary:
	return _ground().merged(
		{"heights": range(3600).map(func(i: int) -> int: return (i % 60 + i / 60) * 25)}, true
	)


## A row of them 2 metres apart on a steep slope, where they share the sim's points (#716).
func test_every_building_has_level_ground_to_its_corners() -> void:
	var hills := Hills.new()
	hills.apply(_steep(), 60.0)
	var floors: Array[Rect2] = []
	for i in 5:
		var size: Vector2 = [Vector2(3, 2), Vector2(6, 5), Vector2(8, 6)][i % 3]
		floors.append(Rect2(Vector2(-24.3 + i * 10.0, 3.7 + i % 2), size))
	floors.append(Rect2(Vector2(-24.3, 7.8), Vector2(3, 2)))
	var middles := floors.map(
		func(one: Rect2) -> float: return hills.height_at(one.get_center().x, one.get_center().y)
	)
	assert_gt(_tilt(hills, floors[0]), 0.4, "it's steep there")
	hills.set_floors(floors)
	for i in floors.size():
		assert_lt(_tilt(hills, floors[i]), 0.05)
		var middle := floors[i].get_center()
		assert_almost_eq(hills.height_at(middle.x, middle.y), middles[i], 0.01, "as high as before")
	hills.set_floors([] as Array[Rect2])
	assert_gt(_tilt(hills, floors[0]), 0.4, "the hill is back where nothing stands any more")


func test_a_floor_moves_with_the_land_and_stays_level() -> void:
	var hills := Hills.new()
	var under := Rect2(-4.0, 2.0, 6.0, 5.0)
	hills.set_floors([under] as Array[Rect2])
	hills.apply(_steep(), 60.0)
	assert_lt(_tilt(hills, under), 0.05, "also when the ground comes later")
	var before := hills.height_at(-1.0, 4.5)
	var changed := []
	for cell in 3600:
		var at := Vector2(cell % 60 - 29.5, cell / 60 - 29.5) * 2.0
		if at.distance_to(Vector2(-1.0, 4.5)) < 3.0:
			changed.append([cell, 2000, 0, false])
	hills.apply({"changed": changed}, 60.0, 2.0)
	for i in 5:
		hills.go(0.5)
		assert_lt(_tilt(hills, under), 0.05)
	assert_gt(hills.height_at(-1.0, 4.5), before + 0.5)


func test_only_the_ground_under_a_new_building_changes() -> void:
	var hills := Hills.new()
	hills.apply(_steep(), 60.0)
	var before := hills._fine.duplicate()
	var version := hills.version
	hills.set_floors([Rect2(10.0, 10.0, 6.0, 5.0)] as Array[Rect2])
	assert_eq(hills.version, version, "nothing has to be made again")
	var moved := 0
	for i in before.size():
		if hills._fine[i] != before[i]:
			moved += 1
	assert_between(moved, 10, 70)
