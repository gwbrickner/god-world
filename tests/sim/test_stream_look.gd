extends GutTest
## The lines and beds that the look makes of the sim's streams (look/streams.gd, #541).

const Streams := preload("res://client/look/streams.gd")

const CELL := 2.0
const RADIUS := 60.0


## A stream along x from the middle of the island, without the cells that a hill took.
func _streams(gone := []) -> Streams:
	var cells: Array[Vector2] = []
	for i in 30:
		if i not in gone:
			cells.append(Vector2(1.0 + i * CELL, 1.0))
	var level := func(_x: float, _z: float) -> float: return 1.0
	return Streams.new(cells, CELL, level, RADIUS)


func test_a_whole_one_runs_from_its_spring_into_the_sea() -> void:
	var lines := _streams().lines
	assert_eq(lines.size(), 1)
	assert_true(lines[0].ends_in_sea)
	assert_false(lines[0].is_cut_off())
	assert_lt(lines[0].points[0].x, 2.0)
	assert_gt(lines[0].half[-1], lines[0].half[8], "it gets wider all the way")


func test_what_a_hill_cuts_off_runs_toward_the_sea_into_a_pool() -> void:
	var lines := _streams([12, 13, 14, 15]).lines
	assert_eq(lines.size(), 2)
	var top: Streams.Line = lines.filter(func(one: Streams.Line) -> bool: return one.is_cut_off())[0]
	assert_lt(top.points[0].x, top.points[-1].x, "level land: the end is the one by the sea")
	assert_almost_eq(top.half[-1], top.half[0], 0.01, "round at both ends")
	var widest := 0.0
	for i in range(top.half.size() - 4, top.half.size()):
		widest = maxf(widest, top.half[i])
	assert_almost_eq(widest, Streams.POOL, 0.1)


func test_a_single_cell_left_over_is_no_stream() -> void:
	var streams := _streams([10, 11, 13, 14])
	assert_eq(streams.lines.size(), 2)
	assert_gt(streams.off(Vector2(25.0, 1.0)), 0.0, "no water there")
	assert_eq(streams.dug(Vector2(25.0, 1.0), 1.0), 1.0, "and no bed")
