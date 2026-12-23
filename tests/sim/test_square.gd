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


func test_it_is_full_of_life_and_always_the_same() -> void:
	for world: String in ["one", "two", "three", "four"]:
		var layout := Square.lay_out(world, _ways(5), _everything_is_free)
		assert_gte(layout.size(), 4, world)
		assert_eq(Square.lay_out(world, _ways(5), _everything_is_free), layout)
	var one := Square.lay_out("one", _ways(5), _everything_is_free)
	assert_ne(
		Square.lay_out("two", _ways(5), _everything_is_free), one, "every village has its own"
	)


func test_nothing_stands_in_the_way_to_a_door() -> void:
	for number: int in [3, 5, 8]:
		for one: Array in Square.lay_out("world", _ways(number), _everything_is_free):
			var room: float = Square.GROUPS[one[0]][0]
			assert_gt(one[1].length() - room, 2.5, "the well itself stays free")
			for to in _ways(number):
				var near := Geometry2D.get_closest_point_to_segment(one[1], Vector2.ZERO, to)
				assert_gt(near.distance_to(one[1]) - room, Square.WAY - 0.001)


func test_groups_keep_apart_and_out_of_houses() -> void:
	var house := Rect2(2.0, -12.0, 12.0, 24.0)
	var is_free := func(room: Rect2) -> bool: return not house.intersects(room)
	var layout := Square.lay_out("world", _ways(3), is_free)
	assert_gt(layout.size(), 1)
	for one: Array in layout:
		assert_false(house.has_point(one[1]))
		for other: Array in layout:
			if other != one:
				var rooms: float = Square.GROUPS[one[0]][0] + Square.GROUPS[other[0]][0]
				assert_gt(one[1].distance_to(other[1]), rooms)
	assert_eq(Square.lay_out("w", _ways(3), func(_r: Rect2) -> bool: return false), [])
