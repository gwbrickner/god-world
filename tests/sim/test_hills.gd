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


func test_the_shore_runs_down_into_the_sea() -> void:
	var hills := Hills.new()
	var island := _ground()
	island["heights"].fill(0)
	island["heights"][30] = -100  # the sim's sea, at 1, -59
	hills.apply(island, 58.0)
	assert_almost_eq(hills.height_at(57.0, 1.0), 0.0, 0.001)
	assert_almost_eq(hills.height_at(1.0, -59.0), -0.5, 0.01, "not a step")
	assert_almost_eq(hills.height_at(500.0, 0.0), Hills.SEA, 0.01)


## A message with hills that go up by 10 cm for each metre along x.
func _ground() -> Dictionary:
	var heights := range(3600).map(func(i: int) -> int: return (i % 60) * 20)
	return {"size": 60, "cell": 2.0, "heights": heights, "trodden": [], "water": []}
