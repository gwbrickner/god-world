extends GutTest
## Where the app opens and how one moves around (#555).

const Arrival := preload("res://client/arrival.gd")
const FlyCamera := preload("res://client/fly_camera.gd")
const IslandView := preload("res://client/island_view.gd")
const ViewModel := preload("res://client/view_model.gd")

const SPEED := {"mode": "normal", "until_tick": null, "until_text": null}
const NOON := "summer day 5, year 1, 12:00"

var _model: ViewModel
var _view: IslandView


func before_each() -> void:
	_model = ViewModel.new()
	_view = add_child_autofree(IslandView.new(_model))
	_view.set_process(false)
	_view._daylight.set_process(false)
	_view._camera.set_process(false)


func _house(id: String, x: float, z: float) -> Dictionary:
	var house := {"id": id, "label": "", "x": x, "z": z, "radius": 4, "building": "house"}
	return house.merged({"provides": ["sleep"], "w": 6, "d": 5})


func _show(places: Array) -> void:
	_model.apply("welcome", {"world_id": "here", "time_text": NOON, "speed": SPEED}, 0)
	var well := {"id": "well", "label": "", "x": 0.0, "z": 0.0, "radius": 1.5, "provides": []}
	var mira := {"id": "mira", "name": "Mira Holt", "family": "holt"}
	var body := {"island_radius": 60.0, "places": [well] + places, "villagers": [mira]}
	_model.apply("world_static", body, 0)
	_snapshot(Vector2(3.0, 3.0))


func _snapshot(at: Vector2) -> void:
	var mira := {"id": "mira", "x": at.x, "z": at.y, "activity": "", "needs": {}}
	var body := {"time_text": NOON, "speed": SPEED, "villagers": [mira]}
	_model.apply("snapshot", body, _model.tick + 1)
	_view._process(0.05)


func test_it_opens_low_and_close_with_the_houses_in_the_picture() -> void:
	var houses := []
	for i in 6:  # all on one side of the well
		houses.append(_house("house_%d" % i, -20.0 + i * 8.0, -16.0 - i % 2 * 8.0))
	_show(houses)
	var camera := _view._camera
	assert_almost_eq(camera.position.y, Arrival.UP, 0.5)
	assert_almost_eq(Vector2(camera.position.x, camera.position.z).length(), Arrival.BACK, 0.1)
	assert_almost_eq(camera.rotation.x, -Arrival.DOWN, 0.01)
	assert_gt(camera.position.z, 5.0, "on the side from where one sees them")
	var seen := 0
	for house: Dictionary in houses:
		var way := Vector3(house["x"], 1.0, house["z"]) - camera.position
		seen += int(rad_to_deg(way.angle_to(-camera.basis.z)) < 45.0)
	assert_gt(seen, 4)


func test_never_in_a_house_or_a_tree() -> void:
	var houses := []
	var trees := []
	for way in Arrival.WAYS:
		var at := Vector2.from_angle(TAU * way / Arrival.WAYS) * Arrival.BACK
		if absi(way - 7) > 1:  # a gap wide enough for the room it keeps to a tree
			trees.append(at)
	var flat := func(_x: float, _z: float) -> float: return 0.0
	var none: Array[AABB] = []
	var free := Arrival.view(Vector2.ZERO, none, trees, flat)
	assert_almost_eq(Vector2(free.origin.x, free.origin.z).angle(), TAU * 7 / Arrival.WAYS, 0.01)
	for way in range(6, 9):
		trees.append(Vector2.from_angle(TAU * way / Arrival.WAYS) * Arrival.BACK)
	var over := Arrival.view(Vector2.ZERO, none, trees, flat)
	assert_gt(over.origin.y, Arrival.TREE_TOPS, "over the trees, if they're on every side")
	houses = [AABB(Vector3(-30, 0, -30), Vector3(60, 10, 60))] as Array[AABB]
	var above := Arrival.view(Vector2.ZERO, houses, [], flat)
	assert_gt(above.origin.y, 10.0, "over the roofs, if there's no room beside them")
	var hill := func(x: float, _z: float) -> float: return maxf(x, 0.0)
	for way in 8:
		var view := Arrival._from(Vector2.ZERO, TAU * way / 8.0, Arrival.UP, hill)
		assert_gt(view.origin.y, hill.call(view.origin.x, 0.0) + 6.0, "not in a hill")


func test_next_time_it_opens_where_he_left_it() -> void:
	var left := Transform3D(Basis.from_euler(Vector3(-0.3, 1.0, 0.0)), Vector3(20.0, 4.0, -9.0))
	_view.viewpoint.left_at = left
	assert_eq(_view.viewpoint.now(), Transform3D.IDENTITY, "nothing to remember yet")
	_show([])
	assert_eq(_view._camera.position, left.origin)
	assert_true(_view.viewpoint.now().is_equal_approx(left))
	_snapshot(Vector2(3.0, 3.0))
	assert_eq(_view._camera.position, left.origin, "it arrives only once")


func test_but_not_in_a_house_that_was_built_there() -> void:
	_view.viewpoint.left_at = Transform3D(Basis(), Vector3(20.0, 2.0, 10.0))
	_show([_house("new", 20.0, 10.0)])
	assert_gt(_view._camera.position.distance_to(Vector3(20.0, 2.0, 10.0)), 8.0)


func test_a_hill_that_grows_under_it_lifts_it() -> void:
	var camera: FlyCamera = add_child_autofree(FlyCamera.new())
	var hill := [0.0]
	camera.ground = func(_x: float, _z: float) -> float: return hill[0]
	camera.position = Vector3(5.0, 2.0, 5.0)
	camera.stay_inside()
	assert_eq(camera.position.y, 2.0)
	hill[0] = 6.0
	camera.stay_inside()
	assert_almost_eq(camera.position.y, 6.0 + FlyCamera.MIN_HEIGHT, 0.001)


func test_the_wheel_goes_to_the_mouse_in_steps_that_get_smaller() -> void:
	var camera: FlyCamera = add_child_autofree(FlyCamera.new())
	camera.set_process(false)
	var target := Vector3(4.0, 0.0, 6.0)
	camera.under = func(_at: Vector2) -> Vector3: return target
	var last := INF
	for i in 60:
		var before := camera.position.distance_to(target)
		camera.zoom(1, Vector2.ZERO)
		for n in 20:
			camera._process(0.05)
		var step := before - camera.position.distance_to(target)
		assert_lte(step, last + 0.01)
		last = step
	assert_almost_eq(camera.position.distance_to(target), FlyCamera.CLOSEST, 0.15)


func test_out_as_far_as_the_whole_island_fits_and_then_it_is_in_the_middle() -> void:
	var camera: FlyCamera = add_child_autofree(FlyCamera.new())
	camera.set_process(false)
	camera.radius = 60.0
	camera.arrive_at(Transform3D(Basis.from_euler(Vector3(-0.4, 0.9, 0.0)), Vector3(9.0, 9.0, 9.0)))
	for i in 80:
		camera.zoom(-1, Vector2.ZERO)
		for n in 8:
			camera._process(0.05)
	assert_almost_eq(camera.position.length(), camera.farthest(), 0.5)
	assert_between(camera.farthest(), 90.0, 130.0)
	assert_lt((-camera.basis.z).angle_to(-camera.position), 0.15)


func test_slow_near_the_ground_and_fast_high_up() -> void:
	assert_eq(FlyCamera.speed_at(1.0), FlyCamera.SLOWEST)
	assert_between(FlyCamera.speed_at(9.0), 6.0, 12.0)
	assert_gt(FlyCamera.speed_at(60.0), 40.0)


func test_it_goes_along_with_somebody_until_a_key_is_pressed() -> void:
	_show([])
	var camera := _view._camera
	_view.viewpoint.follow("mira", _view.bodies)
	camera._glide.custom_step(FlyCamera.GLIDE_SECONDS)
	var feet: Vector3 = _view.bodies["mira"].position
	assert_almost_eq(camera.position.distance_to(feet), 4.1, 0.4, "close enough for a face")
	_view.bodies["mira"].position += Vector3(2.0, 0.0, 1.0)
	var before := camera.position
	camera._process(0.05)
	assert_almost_eq(camera.position - before, Vector3(2.0, 0.0, 1.0), Vector3.ONE * 0.01)
	camera.look(Vector2(80.0, 0.0))
	var face: Vector3 = _view.bodies["mira"].position + Vector3.UP * FlyCamera.FACE
	assert_lt((-camera.basis.z).angle_to(face - camera.position), 0.05, "around them")
	camera.fly(Vector3.LEFT, 0.5)
	assert_false(camera.is_following())
	_view.viewpoint.follow("nobody", _view.bodies)
	assert_false(camera.is_following())


func test_home_goes_back_to_the_village() -> void:
	_show([_house("home", 10.0, -14.0)])
	var home := _view._camera.position
	_view._camera.fly(Vector3.BACK, 40.0)
	_view.viewpoint.go_home()
	_view._camera._glide.custom_step(FlyCamera.GLIDE_SECONDS)
	assert_almost_eq(_view._camera.position, home, Vector3.ONE * 0.01)
