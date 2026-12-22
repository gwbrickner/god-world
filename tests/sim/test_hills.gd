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


func test_a_path_that_gets_more_worn_does_not_draw_the_ground_again() -> void:
	var hills := Hills.new()
	hills.apply(_ground(), 60.0)
	var drawn := hills.version
	hills.apply({"changed": [[1800, _ground()["heights"][1800], 90, false]]}, 60.0)
	assert_eq(hills.version, drawn)
	hills.apply({"changed": [[1800, 390, 90, false]]}, 60.0)
	assert_eq(hills.version, drawn + 1)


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
	assert_almost_eq(hills.height_at(0.0, 50.5), Hills.SEA_LEVEL + Hills.DRY, 0.02)
	for out in range(53, 70):
		assert_lt(hills.height_at(0.0, out), Hills.SEA_LEVEL, "the sea goes on")
	assert_almost_eq(hills.height_at(20.0, 52.0), 7.9, 0.01, "hills beside it stay")
	assert_almost_eq(hills.height_at(-20.0, 0.0), before, 0.001)


## A message with hills that go up by 10 cm for each metre along x.
func _ground() -> Dictionary:
	var heights := range(3600).map(func(i: int) -> int: return (i % 60) * 20)
	return {"size": 60, "cell": 2.0, "heights": heights, "trodden": [], "water": []}
