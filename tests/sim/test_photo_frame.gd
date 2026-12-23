extends GutTest
## The parchment round a photo of the village (#533).

const Frames := preload("res://client/look/frames.gd")
const PhotoFrame := preload("res://client/look/photo_frame.gd")

const LONG := "The winter when we had nothing left but bread, and everybody sang all the same"

var _font: Font = load("res://client/fonts/im_fell_english.ttf")


func _frame(wide: int, high: int, line := "", season := "summer") -> PhotoFrame:
	var frame: PhotoFrame = autofree(PhotoFrame.new(_font))
	frame.show_photo(Image.create_empty(wide, high, false, Image.FORMAT_RGB8), season)
	frame.write(line, "Summer, day 4, year 3")
	return frame


func test_the_whole_photo_is_seen_in_its_own_size() -> void:
	for size: Vector2i in [Vector2i(1920, 1080), Vector2i(3840, 2160), Vector2i(1080, 1920)]:
		var frame := _frame(size.x, size.y)
		assert_eq(frame.opening().size, Vector2(size))
		assert_true(Rect2(Vector2.ZERO, frame.size).encloses(frame.opening()))


func test_the_border_grows_with_the_photo() -> void:
	var small := _frame(1920, 1080)
	var large := _frame(3840, 2160)
	assert_almost_eq(large.size, small.size * 2.0, Vector2.ONE)


func test_a_short_line_is_large_and_a_long_one_still_fits() -> void:
	var short: Array = _frame(1920, 1080, "The first bread").fitted()
	assert_eq(short, [["The first bread"], PhotoFrame.LINE_SIZE])
	for line: String in [LONG, LONG + ". " + LONG, LONG.replace(" ", ""), LONG.repeat(9)]:
		for size: Vector2i in [Vector2i(1920, 1080), Vector2i(1080, 1920)]:
			var frame := _frame(size.x, size.y, line)
			var fitted := frame.fitted()
			assert_lte(fitted[0].size(), 2)
			assert_gte(fitted[1], PhotoFrame.SMALLEST)
			for row: String in fitted[0]:
				var wide := _font.get_string_size(row, HORIZONTAL_ALIGNMENT_LEFT, -1, fitted[1]).x
				assert_lte(wide, frame.size.x - 2.0 * PhotoFrame.CLEAR, row)


func test_two_rows_and_the_date_fit_under_the_photo() -> void:
	var frame := _frame(1080, 1920, LONG)
	var fitted := frame.fitted()
	assert_eq(fitted[0].size(), 2)
	var high: float = 2.0 * fitted[1] * 1.08 + PhotoFrame.DATE_SIZE * 1.1
	assert_lt(high, frame.size.y - frame.opening().end.y - 30.0)


func test_every_season_has_its_corners() -> void:
	var middle := Vector2i.ONE * int(PhotoFrame.CORNER)
	for season: String in ["spring", "summer", "autumn", "winter"]:
		var drawn := Frames.part("photo_" + season).get_image()
		assert_gt(drawn.get_pixelv(middle).a, 0.9, "%s covers the photo's corner" % season)
		assert_eq(drawn.get_pixel(230, 230).a, 0.0, "and leaves the photo free")
