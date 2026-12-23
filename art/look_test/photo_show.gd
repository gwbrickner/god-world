extends Node
## Four photos of the village in their frames, one for each season.
##   godot --path art/look_test res://photo_show.tscn      # shots/sheet_photos.jpg

const FONT := "../../sim/client/fonts/im_fell_english.ttf"
const PHOTOS := [
	["first_day", "spring", "They found the island", "Spring, day 1, year 1"],
	["gifts", "summer", "", "Summer, day 4, year 3"],
	["wedding", "autumn", "Lise and Oskar", "Autumn, day 2, year 6"],
	[
		"small_village_people_winter_dusk",
		"winter",
		"The winter when we had nothing left but bread, and everybody sang all the same",
		"Winter, day 5, year 9"
	],
]
const WIDE := 960


func _ready() -> void:
	var font := FontFile.new()
	font.load_dynamic_font(ProjectSettings.globalize_path("res://").path_join(FONT))
	var all: Image
	for i in PHOTOS.size():
		var about: Array = PHOTOS[i]
		var photo := Image.load_from_file(
			ProjectSettings.globalize_path("res://shots/%s.jpg" % about[0])
		)
		var frame := PhotoFrame.new(font)
		frame.show_photo(photo, about[1])
		frame.write(about[2], about[3])
		var whole := await frame.picture(self)
		frame.free()
		whole.convert(Image.FORMAT_RGBA8)
		if "--large" in OS.get_cmdline_user_args():
			whole.save_png(ProjectSettings.globalize_path("res://shots/photo_%s.png" % about[1]))
		var high := roundi(WIDE * float(whole.get_height()) / whole.get_width())
		whole.resize(WIDE, high, Image.INTERPOLATE_LANCZOS)
		if not all:
			all = Image.create_empty(WIDE * 2, high * 2, false, Image.FORMAT_RGBA8)
			all.fill(Color("5b4a3a"))
		all.blend_rect(
			whole,
			Rect2i(Vector2i.ZERO, whole.get_size()),
			Vector2i(i % 2, i / 2) * Vector2i(WIDE, high)
		)
	all.convert(Image.FORMAT_RGB8)
	all.save_jpg(ProjectSettings.globalize_path("res://shots/sheet_photos.jpg"), 0.88)
	print("photo_show: done")
	get_tree().quit()
