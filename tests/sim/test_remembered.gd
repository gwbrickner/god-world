extends GutTest
## The stars of those who died (#533).

const ModelLibrary := preload("res://client/model_library.gd")
const Remembered := preload("res://client/look/remembered.gd")

var _stars: Remembered


func before_each() -> void:
	_stars = add_child_autofree(Remembered.new(ModelLibrary.new().materials().palette))
	_stars.set_night(1.0)


func _dead(count: int) -> Array:
	return range(count).map(
		func(i: int) -> Dictionary: return {"id": "person_%d" % i, "trade": "fisher", "age": 61}
	)


func _degrees(a: String, b: String) -> float:
	return rad_to_deg(_stars.ways[a].angle_to(_stars.ways[b]))


func _camera_at(way: Vector3) -> Camera3D:
	var camera: Camera3D = add_child_autofree(Camera3D.new())
	camera.look_at_from_position(Vector3(4.0, 3.0, -7.0), Vector3(4.0, 3.0, -7.0) + way)
	return camera


func test_everybody_has_a_place_of_their_own_above_the_hills() -> void:
	_stars.show_dead(_dead(60))
	assert_eq(_stars.ways.size(), 60)
	for a in 60:
		var high := rad_to_deg(asin(_stars.ways["person_%d" % a].y))
		assert_between(high, Remembered.LOWEST - 0.1, Remembered.HIGHEST + 0.1)
		for b in a:
			var apart := _degrees("person_%d" % a, "person_%d" % b)
			assert_gt(apart, Remembered.REACH * 1.5, "%d and %d" % [a, b])


func test_nobody_moves_when_somebody_else_dies() -> void:
	_stars.show_dead(_dead(10))
	var before := _stars.ways.duplicate()
	_stars.show_dead(_dead(40))
	for id: String in before:
		assert_eq(_stars.ways[id], before[id])
	# And somebody who starts the app later sees the same sky.
	var again: Remembered = add_child_autofree(
		Remembered.new(ModelLibrary.new().materials().palette)
	)
	again.show_dead(_dead(40))
	assert_eq(again.ways, _stars.ways)


func test_a_couple_is_next_to_each_other() -> void:
	var dead := _dead(20)
	dead.append({"id": "hanne", "partner": "person_3"})
	dead.append({"id": "jory", "partner": "somebody alive"})
	_stars.show_dead(dead)
	assert_almost_eq(_degrees("hanne", "person_3"), Remembered.BESIDE, 0.2)
	assert_true(_stars.ways.has("jory"))


func test_pointing_at_the_stars_says_who_it_was() -> void:
	_stars.show_dead(_dead(12))
	var camera := _camera_at(_stars.ways["person_5"])
	await wait_physics_frames(1)
	var middle := camera.get_viewport().get_visible_rect().size / 2.0
	assert_eq(_stars.at(camera, middle), "person_5")
	assert_gt(_stars.under(camera, "person_5").y, middle.y, "the name is below")
	var down := _camera_at(Vector3(0.1, -1.0, 0.1))
	assert_eq(_stars.at(down, middle), "", "nobody's in the ground")
	_stars.set_night(0.0)
	assert_eq(_stars.at(camera, middle), "", "and nobody's there by day")


func test_when_there_are_too_many_the_oldest_go_out() -> void:
	_stars.show_dead(_dead(Remembered.MOST + 7))
	assert_eq(_stars.ways.size(), Remembered.MOST)
	assert_false(_stars.ways.has("person_6"))
	assert_true(_stars.ways.has("person_7"))


func test_every_trade_has_a_shape_and_every_shape_is_whole() -> void:
	var jobs := DirAccess.get_files_at(
		ProjectSettings.globalize_path("res://").path_join("../content/jobs")
	)
	assert_gt(jobs.size(), 5)
	for file in jobs:
		assert_has(Remembered.TRADES, file.get_basename())
	for shape: String in Remembered.TRADES.values() + Remembered.OTHERS + [Remembered.CHILD]:
		var drawn: Array = Remembered.SHAPES[shape]
		assert_between(drawn[0].size(), 5, 9)
		for i in drawn[0].size():
			assert_true(
				drawn[1].any(func(join: Array) -> bool: return i in join), "%s %d" % [shape, i]
			)
	assert_eq(Remembered.shape_of({"id": "a", "trade": "fisher", "age": 7}), Remembered.CHILD)
	assert_has(Remembered.OTHERS, Remembered.shape_of({"id": "a"}))


func test_the_dead_and_no_one_else() -> void:
	_stars.show_dead([])
	assert_eq(_stars._figures[0].size(), 0)
	_stars.show_dead(_dead(2))
	assert_eq(_stars._figures[0].size(), 2 * Remembered.SHAPES["fish"][0].size())
	assert_eq(_stars._figures[1].size(), 2 * Remembered.SHAPES["fish"][1].size())
	_stars.point_at("person_1")
	_stars.show_dead(_dead(1))
	assert_eq(_stars.ways.keys(), ["person_0"], "whoever was pointed at may be gone")
