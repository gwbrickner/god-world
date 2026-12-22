extends Control
## A mock-up of the app's windows with the frames, the icons and portraits, over a picture of the
## village. Nothing in it works. It's there to see that the parts fit.
##   godot --path art/look_test res://windows.tscn -- --shots      # saves shots/windows.jpg
## and shots/sheet_portraits.jpg

const SIZE := Vector2i(1920, 1080)
const INK := Color("#3B2F25")
const LIGHT := Color("#FDF3DC")
const VILLAGE := "res://shots/gifts.jpg"
const STORES := {"food": 42, "wood": 31, "stone": 18, "tool": 6, "clay": 9, "fibre": 14}
const FACES := "res://sheet_people.json"

var _palette := Palette.new("summer")
var _models := ModelSet.new(Paints.new(_palette))
var _people := People.new(_models, _palette)
var _portrait := Portrait.new(_palette)
var _title := SystemFont.new()
var _text := SystemFont.new()
var _view := SubViewport.new()


func _ready() -> void:
	# The real fonts are for the app to bring. These are the PC's own that come close.
	_title.font_names = PackedStringArray(["Palatino Linotype", "Georgia", "serif"])
	_title.font_weight = 700
	_text.font_names = PackedStringArray(["Nunito", "Segoe UI", "sans-serif"])
	_text.font_weight = 600
	add_child(_portrait)
	_view.size = SIZE
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	var picture := TextureRect.new()
	picture.texture = _view.get_texture()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(picture)
	await _windows()
	if "--shots" in OS.get_cmdline_user_args():
		await _save("windows")
		await _check_night()
		for child in _view.get_children():
			child.free()
		await _faces()
		await _save("sheet_portraits")
		get_tree().quit()
	print("windows: ready")


func _save(name_of_file: String) -> void:
	for i in 4:
		await get_tree().process_frame
	var picture := _view.get_texture().get_image()
	picture.save_jpg(ProjectSettings.globalize_path("res://shots/%s.jpg" % name_of_file), 0.85)


func _windows() -> void:
	var village := TextureRect.new()
	village.texture = ImageTexture.create_from_image(
		Image.load_from_file(ProjectSettings.globalize_path(VILLAGE))
	)
	_view.add_child(village)
	_time_sign()
	_stores()
	await _request()
	await _villager()
	_command()


func _frame(name_of_frame: String, at: Rect2) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Frames.box(name_of_frame))
	panel.position = at.position
	panel.size = at.size
	_view.add_child(panel)
	return panel


func _label(text: String, size_of_text: int, color := INK, font: Font = null) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", font if font else _text)
	label.add_theme_font_size_override("font_size", size_of_text)
	label.add_theme_color_override("font_color", color)
	return label


func _icon(kind: String, id: String, wide: int) -> TextureRect:
	return _picture(Frames.icon(kind, id), wide)


func _picture(texture: Texture2D, wide: int) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2.ONE * wide
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return icon


func _button(text: String, look: String, kind := "", id := "") -> Button:
	var button := Button.new()
	button.text = text
	Frames.dress(button, look)
	button.add_theme_font_override("font", _text)
	button.add_theme_font_size_override("font_size", 21)
	button.add_theme_color_override("font_color", INK if look == "button" else LIGHT)
	button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if id:
		button.icon = Frames.icon(kind, id)
		button.add_theme_constant_override("icon_max_width", 28)
	return button


func _time_sign() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_frame("sign", Rect2(610, 14, 700, 76)).add_child(row)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(_icon("seasons", "summer", 38))
	row.add_child(_label("Summer, day 4", 25, LIGHT, _title))
	row.add_child(_icon("weather", "clear", 38))
	row.add_child(_label("19:40", 25, LIGHT, _title))
	var speeds := HBoxContainer.new()
	speeds.position = Vector2(806, 94)
	_view.add_child(speeds)
	# No pause: the world never stands still.
	for id: String in ["normal", "fast", "until_morning", "until_season", "days"]:
		var button := _button("", "button", "speeds", id)
		if id == "normal":
			button.add_theme_stylebox_override("normal", Frames.box("button_down"))
		speeds.add_child(button)


func _stores() -> void:
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	_frame("board", Rect2(24, 24, 200, 0)).add_child(rows)
	for id: String in STORES:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		row.add_child(_icon("items", id, 42))
		row.add_child(_label(str(STORES[id]), 26, LIGHT, _title))
		rows.add_child(row)


## A villager's face in its ring.
func _face(who: Dictionary, wide: int) -> Control:
	var model := _people.place(_portrait.stage, who, Vector3.ZERO)
	return Frames.face(await _portrait.take(model, who.get("size", "adult")), wide)


func _request() -> void:
	var who := {
		"trade": "farmer", "cut": "dress", "hair": "hair_bun", "skin": 1, "hair_colour": "hair_2"
	}
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 14)
	_frame("note", Rect2(1440, 40, 450, 0)).add_child(rows)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	rows.add_child(top)
	top.add_child(await _face(who, 128))
	var names := VBoxContainer.new()
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(names)
	names.add_child(_label("Elsbeth", 30, INK, _title))
	var trade := HBoxContainer.new()
	trade.add_child(_icon("jobs", "farmer", 28))
	trade.add_child(_label("Farmer", 20))
	names.add_child(trade)
	var words := _label(
		"“The rats got into the grain again. Could we have a cat for the storehouse?”", 22
	)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(words)
	var answers := HBoxContainer.new()
	answers.add_theme_constant_override("separation", 12)
	rows.add_child(answers)
	answers.add_child(_button("Yes", "button_yes", "answers", "yes_light"))
	answers.add_child(_button("No", "button_no", "answers", "no_light"))
	var pin := _picture(Frames.part("pin"), 36)
	pin.position = Vector2(1646, 32)
	_view.add_child(pin)


func _villager() -> void:
	var who := {
		"trade": "scholar",
		"cut": "robe",
		"hair": "hair_ring",
		"size": "elder",
		"beard": true,
		"skin": 3
	}
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 10)
	_frame("paper", Rect2(1400, 580, 490, 400)).add_child(rows)
	var space := Control.new()
	space.custom_minimum_size.y = 34
	rows.add_child(space)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 18)
	rows.add_child(top)
	top.add_child(await _face(who, 150))
	var facts := VBoxContainer.new()
	facts.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(facts)
	for fact: Array in [["jobs", "scholar", "Scholar"], ["seasons", "autumn", "71 years old"]]:
		var row := HBoxContainer.new()
		row.add_child(_icon(fact[0], fact[1], 28))
		row.add_child(_label(fact[2], 21))
		facts.add_child(row)
	var rule := Panel.new()
	rule.add_theme_stylebox_override("panel", Frames.box("rule"))
	rule.custom_minimum_size.y = 12
	rows.add_child(rule)
	var words := _label("Is writing down which herbs grew back after the dry year.", 21)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(words)
	var name_on_it := _label("Old Wendel", 28, LIGHT, _title)
	name_on_it.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_frame("ribbon", Rect2(1475, 560, 340, 64)).add_child(name_on_it)
	var seal := _picture(Frames.part("seal"), 92)
	seal.position = Vector2(1790, 890)
	_view.add_child(seal)


func _command() -> void:
	var row := HBoxContainer.new()
	row.position = Vector2(560, 1000)
	row.add_theme_constant_override("separation", 10)
	_view.add_child(row)
	var line := LineEdit.new()
	line.placeholder_text = "Tell your village something"
	line.custom_minimum_size = Vector2(560, 56)
	for look: String in ["normal", "focus"]:
		line.add_theme_stylebox_override(look, Frames.box("field"))
	line.add_theme_font_override("font", _text)
	line.add_theme_font_size_override("font_size", 22)
	line.add_theme_color_override("font_placeholder_color", Color(INK, 0.65))
	row.add_child(line)
	row.add_child(_button("Say it", "button"))
	row.add_child(_button("Not now", "button"))
	(row.get_child(2) as Button).disabled = true


## The same face by day and in a snowy night must be the same picture.
func _check_night() -> void:
	var who := {"size": "adult", "trade": "farmer", "skin": 2}
	var pictures: Array[Image] = []
	for much: float in [0.0, 1.0]:
		for word: String in ["lamps", "moonlit", "snow_cover", "wet", "weather_fade"]:
			RenderingServer.global_shader_parameter_set(word, much)
		RenderingServer.global_shader_parameter_set("weather_color", Color(0.2, 0.3, 0.6))
		var model := _people.place(_portrait.stage, who, Vector3.ZERO)
		pictures.append((await _portrait.take(model)).get_image())
	for word: String in ["lamps", "moonlit", "snow_cover", "wet", "weather_fade"]:
		RenderingServer.global_shader_parameter_set(word, 0.0)
	var most := 0.0
	for y in range(0, pictures[0].get_height(), 4):
		for x in range(0, pictures[0].get_width(), 4):
			var a := pictures[0].get_pixel(x, y)
			var b := pictures[1].get_pixel(x, y)
			most = maxf(most, absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b))
	print("windows: a portrait by night differs by %.3f" % most)
	if most > 0.03:
		push_error("A portrait changes with the night or the weather")


## Everyone from the contact sheet of people, as a portrait.
func _faces() -> void:
	var back := _frame("board", Rect2(Vector2.ZERO, SIZE))
	var grid := HFlowContainer.new()
	grid.alignment = FlowContainer.ALIGNMENT_CENTER
	back.add_child(grid)
	var sheets: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FACES))
	var count := 0
	for sheet: String in ["people", "people_any"]:
		for tile: Array in sheets[sheet][1]:
			for thing: Variant in tile[3]:
				if thing is Dictionary and thing.has("who") and count < 28:
					count += 1
					grid.add_child(await _face(thing["who"], 240))
