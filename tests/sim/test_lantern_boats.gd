extends GutTest
## The paper boats on the evening after a funeral (#470).

const LanternBoats := preload("res://client/look/lantern_boats.gd")
const ModelLibrary := preload("res://client/model_library.gd")

const SEA := -0.6
const OUT := Vector2(0.0, 1.0)
const COLOURS := ["red", "blue", "yellow", "green"]


## A round island with a beach that gets lower all the way.
func _height(x: float, z: float) -> float:
	return (50.0 - Vector2(x, z).length()) * 0.25 + 0.2


func _spots(count: int) -> Array:
	return LanternBoats.along_the_shore(Vector2(0.0, 48.0), OUT, count, _height, SEA)


func _boats(count: int, key := "somebody") -> LanternBoats:
	var library := ModelLibrary.new()
	var palette = library.materials().palette
	var boats := LanternBoats.new(library.model_set(), palette, _spots(count), OUT, COLOURS, key)
	return add_child_autofree(boats)


func test_people_kneel_on_land_and_boats_are_in_the_water() -> void:
	var spots := _spots(20)
	assert_eq(spots.size(), 20)
	for spot: Array in spots:
		var stand: Vector3 = spot[0]
		var boat: Vector3 = spot[1]
		assert_gt(stand.y, SEA - 0.05, "nobody kneels in deep water")
		assert_lt(_height(boat.x, boat.z), SEA - 0.05, "the boat floats")
		assert_almost_eq(boat.y, SEA, 0.001)
		assert_lt(stand.distance_to(boat), 0.7, "they can reach it")


func test_there_is_no_spot_where_there_is_no_water() -> void:
	var inland := func(_x: float, _z: float) -> float: return 1.0
	assert_eq(LanternBoats.along_the_shore(Vector2.ZERO, OUT, 5, inland, SEA), [])


func test_boats_never_meet() -> void:
	var boats := _boats(LanternBoats.MOST)
	var nearest := INF
	for minute in range(0, 120, 2):
		for a in LanternBoats.MOST:
			for b in a:
				if boats.light_of(a, minute) > 0.0 and boats.light_of(b, minute) > 0.0:
					var room := boats.place_of(a, minute).distance_to(boats.place_of(b, minute))
					nearest = minf(nearest, room)
	assert_gt(nearest, 0.55, "a boat is this long")


func test_they_go_out_one_by_one_and_far_away() -> void:
	var boats := _boats(12)
	assert_eq(boats.light_of(5, 1.0), 0.0, "not on the water yet")
	assert_eq(boats.light_of(5, 5 * LanternBoats.EVERY + 1.0), 1.0)
	var lit := []
	for minute in range(0, 130, 10):
		lit.append(
			range(12).filter(func(i: int) -> bool: return boats.light_of(i, minute) > 0.0).size()
		)
	assert_eq(lit[2], 12)
	assert_between(lit[8], 1, 11, "some are out, and some aren't")
	assert_eq(lit[-1], 0)
	assert_false(LanternBoats.is_over(90.0))
	assert_true(LanternBoats.is_over(130.0))
	for i in 12:
		assert_gt(boats.place_of(i, 58.0 + i * LanternBoats.EVERY).z, 48.0 + 30.0)


func test_the_minutes_alone_say_where_they_are() -> void:
	var slowly := _boats(6)
	for minute in 45:
		slowly.go(minute)
	var at_once := _boats(6)
	at_once.go(44.0)
	for i in 6:
		assert_eq(slowly.get_child(i).position, at_once.get_child(i).position)
	assert_ne(at_once.place_of(3, 44.0), _boats(6, "somebody else").place_of(3, 44.0))


func test_each_boat_has_one_colour() -> void:
	var boats := _boats(4)
	for i in 4:
		var parts := {}
		for mesh in boats.get_child(i).find_children("*", "MeshInstance3D", true, false):
			parts[String(mesh.name).left(-5)] = true
		assert_eq(parts.keys().size(), 3)
		assert_true(COLOURS[i] in parts, "the family's colour")


func test_the_light_goes_with_them() -> void:
	var boats := _boats(6)
	boats.go(5.0)
	assert_true(boats._lights.any(func(one: Light3D) -> bool: return one.visible))
	boats.go(50.0)
	assert_false(boats._lights.any(func(one: Light3D) -> bool: return one.visible))
