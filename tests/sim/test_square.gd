extends GutTest
## What stands around the well (#556).

const Square := preload("res://client/square.gd")


func _ways(number: int) -> Array[Vector2]:
	var ways: Array[Vector2] = []
	for i in number:
		ways.append(Vector2.from_angle(TAU * i / number + 0.2) * 20.0)
	return ways


func _everything_is_free(_room: Rect2) -> bool:
	return true


func _is_all_free(_room: Rect2) -> bool:
	return true


## Every thing in it, as [place, room, number of its group].
func _things(layout: Array) -> Array:
	var found := []
	for group: Array in layout:
		for thing: int in group[3]:
			found.append([Square.spot_of(group, thing), Square.room_of(group[0], thing), group[0]])
	return found


func test_it_is_full_of_life_and_always_the_same() -> void:
	for world: String in ["one", "two", "three", "four"]:
		var layout := Square.lay_out(world, _ways(5), _is_all_free)
		assert_gte(layout.size(), 5, world)
		assert_eq(Square.lay_out(world, _ways(5), _is_all_free), layout)
	var one := Square.lay_out("one", _ways(5), _is_all_free)
	assert_ne(Square.lay_out("two", _ways(5), _is_all_free), one, "every village has its own")


func test_a_big_village_has_something_there_too() -> void:
	for world: String in ["one", "two", "three", "four"]:
		assert_gte(_things(Square.lay_out(world, _ways(24), _is_all_free)).size(), 6, world)


func test_nothing_stands_there_alone() -> void:
	for number: int in [5, 24, 30]:
		for group: Array in Square.lay_out("world", _ways(number), _is_all_free):
			assert_gte(group[3].size(), Square.TOGETHER)


func test_nothing_stands_in_the_way_to_a_door() -> void:
	for number: int in [3, 8, 24]:
		for thing: Array in _things(Square.lay_out("world", _ways(number), _is_all_free)):
			assert_gt(thing[0].length() - thing[1], 2.5, "the well itself stays free")
			for to in _ways(number):
				var near := Geometry2D.get_closest_point_to_segment(thing[0], Vector2.ZERO, to)
				assert_gt(near.distance_to(thing[0]) - thing[1], Square.WAY - 0.001)


func test_groups_keep_apart_and_out_of_houses() -> void:
	var house := Rect2(2.0, -12.0, 12.0, 24.0)
	var is_free := func(room: Rect2) -> bool: return not house.intersects(room)
	var things := _things(Square.lay_out("world", _ways(3), is_free))
	assert_gt(things.size(), 5)
	for one: Array in things:
		assert_false(house.has_point(one[0]))
		for other: Array in things:
			if other[2] != one[2]:
				assert_gt(one[0].distance_to(other[0]), one[1] + other[1] + 1.0)
	assert_eq(Square.lay_out("w", _ways(3), func(_r: Rect2) -> bool: return false), [])


func test_what_is_laid_out_is_what_one_sees() -> void:
	var group := [0, Vector2(3.0, 5.0), 0.8, [0, 1]]
	var there := Transform3D(Basis(Vector3.UP, group[2]), Vector3(3.0, 0.0, 5.0))
	var daisies := there * Vector3(-1.15, 0.0, 0.1)
	assert_almost_eq(Square.spot_of(group, 1), Vector2(daisies.x, daisies.z), Vector2(0.01, 0.01))
