extends GutTest
## What marks out a site before anybody has worked on it (#726), and the jars that come one by one.

const ModelSet := preload("res://client/look/model_set.gd")
const Paints := preload("res://client/look/paints.gd")
const Palette := preload("res://client/look/palette.gd")
const SiteMarks := preload("res://client/look/site_marks.gd")

const SIZES: Array[Vector2] = [Vector2(2, 2), Vector2(3, 2), Vector2(6, 5), Vector2(12, 9)]


func _marks(size: Vector2, height_at := Callable()) -> SiteMarks:
	var models := ModelSet.new(Paints.new(Palette.new("summer")))
	return add_child_autofree(SiteMarks.new(models, size, "site_1", height_at))


func test_pegs_stand_all_the_way_around_and_outside() -> void:
	for size in SIZES:
		var pegs := SiteMarks.pegs_around(size)
		assert_gte(pegs.size(), 4)
		for i in pegs.size():
			var peg := pegs[i]
			assert_true(absf(peg.x) > size.x / 2.0 or absf(peg.y) > size.y / 2.0, "%s" % peg)
			var next := pegs[(i + 1) % pegs.size()]
			assert_between(peg.distance_to(next), 0.5, SiteMarks.LONGEST + 0.001)


func test_the_string_goes_from_peg_to_peg_without_a_gap() -> void:
	for size in SIZES:
		var marks := _marks(size)
		var pieces := marks._string.get_children().filter(
			func(piece: Node3D) -> bool: return piece.position.y > 0.1
		)
		assert_eq(pieces.size(), SiteMarks.pegs_around(size).size() * SiteMarks.PIECES)
		for piece: MeshInstance3D in pieces:
			assert_gt(piece.position.y, 0.15, "it hangs, but not down to the ground")
			assert_almost_eq(piece.basis.determinant(), piece.basis.x.length(), 0.001)
		for i in range(0, pieces.size(), SiteMarks.PIECES):
			var one: Node3D = pieces[i]
			var other: Node3D = pieces[i + 1]
			var far := one.position.distance_to(other.position)
			var reach := (one.basis.x.length() + other.basis.x.length()) * SiteMarks.PIECE / 2.0
			assert_gte(reach, far)


func test_posts_lie_there_as_soon_as_wood_has_come() -> void:
	var marks := _marks(Vector2(3, 2))
	var shown := func() -> int:
		return marks._posts.filter(func(post: Node3D) -> bool: return post.visible).size()
	assert_eq(shown.call(), 0)
	marks.show_ready(0.05)
	assert_eq(shown.call(), 1)
	marks.show_ready(1.0)
	assert_eq(shown.call(), SiteMarks.POSTS)
	for post: MeshInstance3D in marks._posts:
		var box := post.transform * post.get_aabb()
		assert_lt(box.size.x, 3.0 + 0.4, "inside of the string")
	marks.show_string(false)
	assert_false(marks._string.visible)


func test_it_stands_on_the_ground_where_that_goes_up() -> void:
	var marks := _marks(Vector2(6, 5), func(spot: Vector2) -> float: return spot.x * 0.1)
	for piece: Node3D in marks._string.get_children():
		var high: float = piece.position.y - piece.position.x * 0.1
		assert_between(high, -0.01, SiteMarks.STRING_HIGH + 0.01)


func test_every_jar_is_a_part_and_what_is_in_it_another() -> void:
	var jars: Node = autofree(
		(load("res://models/medieval/clay_jars.glb") as PackedScene).instantiate()
	)
	for i in 5:
		assert_not_null(jars.find_child("jars_%d_lod0" % (i + 1), true, false))
	for i in 6:
		assert_not_null(jars.find_child("goods_%d_lod0" % (i + 1), true, false))
	assert_null(jars.find_child("goods_7_lod0", true, false))
