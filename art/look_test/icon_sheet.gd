extends SceneTree
## The contact sheet of the icons, on paper and on wood, big and as small as they get.
##   godot --path art/look_test -s icon_sheet.gd      # saves shots/sheet_icons.jpg

const KINDS := ["powers", "items", "jobs", "seasons", "weather", "answers", "speeds"]
const SIZE := Vector2i(1920, 1080)


func _init() -> void:
	var view := SubViewport.new()
	view.size = SIZE
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var wall := ColorRect.new()
	wall.color = Color("#93C160")
	wall.size = SIZE
	view.add_child(wall)
	var down := 0
	for on: String in ["paper", "board"]:
		var back := PanelContainer.new()
		back.add_theme_stylebox_override("panel", Frames.box(on))
		back.position = Vector2(20, 14 + down)
		back.size = Vector2(1880, 520)
		down += 530
		view.add_child(back)
		var rows := VBoxContainer.new()
		rows.add_theme_constant_override("separation", 8)
		back.add_child(rows)
		var row: HBoxContainer
		var wide := 0
		for kind: String in KINDS:
			for file in ResourceLoader.list_directory("res://ui/" + kind):
				if not file.ends_with(".svg"):
					continue
				if wide % 14 == 0:
					row = HBoxContainer.new()
					row.add_theme_constant_override("separation", 8)
					rows.add_child(row)
				wide += 1
				var one := VBoxContainer.new()
				one.custom_minimum_size.x = 122
				row.add_child(one)
				var both := HBoxContainer.new()
				one.add_child(both)
				for size: int in [80, 28]:
					var icon := TextureRect.new()
					icon.texture = Frames.icon(kind, file.get_basename())
					icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
					icon.custom_minimum_size = Vector2.ONE * size
					icon.size_flags_vertical = Control.SIZE_SHRINK_END
					icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
					both.add_child(icon)
				var label := Label.new()
				label.text = file.get_basename()
				label.add_theme_color_override(
					"font_color", Color("#3B2F25") if on == "paper" else Color("#FBFDFE")
				)
				label.add_theme_font_size_override("font_size", 15)
				one.add_child(label)
	for i in 6:
		await process_frame
	# Without a window there's no picture to save.
	if DisplayServer.get_name() != "headless":
		view.get_texture().get_image().save_jpg("res://shots/sheet_icons.jpg", 0.85)
	print("icons: ready")
	quit()
