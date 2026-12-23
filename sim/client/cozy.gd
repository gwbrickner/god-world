extends RefCounted
## The look of every window and button in the app: one Godot theme from the artist's frames
## (look/frames.gd), in the panel's paper, wood and ink. The fonts are IM Fell English for titles
## and Nunito for reading, both under the SIL Open Font License (fonts/).

const Frames := preload("res://client/look/frames.gd")

const INK := Color("3b2f25")
const SOFT_INK := Color("6a4f38")
const LIGHT := Color("fdf3dc")
const SHADE := Color("d9c7a0")
const LEAF := Color("6f9455")

const TEXT_SIZE := 17
## How thick the reading font is: 400 is thin on wood, 600 reads well.
const WEIGHT := 600
const SMALL_SIZE := 15
const TITLE_SIZE := 24
const ICON_SIZE := 26

## Kinds of labels, buttons and panels besides the plain ones, for `theme_type_variation`.
const TITLE := "Title"
const ON_WOOD := "OnWood"
const TITLE_ON_WOOD := "TitleOnWood"
const SMALL := "Small"
const SMALL_LINKS := "SmallLinks"  # a RichTextLabel
const SMALL_BUTTON := "SmallButton"
const YES := "YesButton"
const NO := "NoButton"
const SIGN := "Sign"
const BOARD := "Board"
const NOTE := "Note"
const RIBBON := "Ribbon"
const CARD := "Card"
const ANSWER := "Answer"
const HIS_LINE := "HisLine"
const THEIR_LINE := "TheirLine"
const LINK := "Link"
const BIG_LINK := "BigLink"  # as large as the text around it

## The frames are drawn for a big window. This much of their inner room is enough here. Paper
## has a line on it that text has to stay clear of.
const ROOM := 0.75
const PAPER_ROOM := 0.95


## `bigger` makes all text that much larger.
static func theme(bigger := 1.0) -> Theme:
	var made := Theme.new()
	var reading := FontVariation.new()
	reading.base_font = load("res://client/fonts/nunito.ttf")
	var weight := TextServerManager.get_primary_interface().name_to_tag("wght")
	reading.variation_opentype = {weight: WEIGHT}
	made.default_font = reading
	made.default_font_size = roundi(TEXT_SIZE * bigger)
	_add_panels(made)
	_add_labels(made, bigger)
	_add_buttons(made, bigger)
	_add_fields(made)
	_add_bars(made, bigger)
	_add_cards(made)
	_add_talk(made, bigger)
	return made


## An icon from the artist in a control of its own, `wide` pixels wide.
static func icon(kind: String, id: String, wide := ICON_SIZE) -> TextureRect:
	return picture(Frames.icon(kind, id), wide)


static func picture(texture: Texture2D, wide: float) -> TextureRect:
	var made := TextureRect.new()
	made.texture = texture
	made.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	made.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	made.custom_minimum_size = Vector2.ONE * wide
	made.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


## Puts an icon on a button. Without text it needs a hint that says what it does.
static func give_icon(button: Button, kind: String, id: String, hint := "") -> void:
	button.icon = Frames.icon(kind, id)
	button.add_theme_constant_override("icon_max_width", ICON_SIZE)
	button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	button.tooltip_text = hint


static func _add_panels(made: Theme) -> void:
	made.set_stylebox("panel", "PanelContainer", _box("paper"))
	made.set_stylebox("panel", "TooltipPanel", _box("field"))
	made.set_color("font_color", "TooltipLabel", INK)
	for kind: Array in [[SIGN, "sign"], [BOARD, "board"], [NOTE, "note"], [RIBBON, "ribbon"]]:
		made.set_type_variation(kind[0], "PanelContainer")
		made.set_stylebox("panel", kind[0], _box(kind[1]))


static func _add_labels(made: Theme, bigger: float) -> void:
	var titles: Font = load("res://client/fonts/im_fell_english.ttf")
	made.set_color("font_color", "Label", INK)
	made.set_color("default_color", "RichTextLabel", INK)
	made.set_type_variation(SMALL_LINKS, "RichTextLabel")
	made.set_font_size("normal_font_size", SMALL_LINKS, roundi(SMALL_SIZE * bigger))
	for kind: Array in [
		[TITLE, INK, TITLE_SIZE],
		[ON_WOOD, LIGHT, TEXT_SIZE],
		[TITLE_ON_WOOD, LIGHT, TITLE_SIZE],
		[SMALL, SOFT_INK, SMALL_SIZE]
	]:
		made.set_type_variation(kind[0], "Label")
		made.set_color("font_color", kind[0], kind[1])
		made.set_font_size("font_size", kind[0], roundi(kind[2] * bigger))
		if kind[2] == TITLE_SIZE:
			made.set_font("font", kind[0], titles)


static func _add_buttons(made: Theme, bigger: float) -> void:
	made.set_type_variation(SMALL_BUTTON, "Button")
	made.set_font_size("font_size", SMALL_BUTTON, roundi((SMALL_SIZE - 1) * bigger))
	for kind: Array in [
		["Button", "button", INK],
		["OptionButton", "button", INK],
		[YES, "button_yes", LIGHT],
		[NO, "button_no", LIGHT]
	]:
		if kind[0] in [YES, NO]:
			made.set_type_variation(kind[0], "Button")
		for look: Array in [
			["normal", ""],
			["hover", "_over"],
			["pressed", "_down"],
			["disabled", "_off"],
			["hover_pressed", "_down"]
		]:
			made.set_stylebox(look[0], kind[0], _box(kind[1] + look[1]))
		made.set_stylebox("focus", kind[0], StyleBoxEmpty.new())
		for state: String in ["", "_hover", "_pressed", "_hover_pressed", "_focus"]:
			made.set_color("font%s_color" % state, kind[0], kind[2])
		made.set_color("font_disabled_color", kind[0], Color(kind[2], 0.5))


## A card is a paper with a button over all of it that nobody sees.
static func _add_cards(made: Theme) -> void:
	made.set_type_variation(CARD, "Button")
	for look: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		made.set_stylebox(look, CARD, StyleBoxEmpty.new())
	made.set_type_variation(ANSWER, "Label")
	made.set_stylebox("normal", ANSWER, _box("paper"))
	made.set_color("font_color", ANSWER, INK)


## What's said in a talk, and a button that's only text.
static func _add_talk(made: Theme, bigger: float) -> void:
	for kind: Array in [[HIS_LINE, SHADE], [THEIR_LINE, LIGHT]]:
		made.set_type_variation(kind[0], "PanelContainer")
		var box := _flat(kind[1], 8)
		box.set_content_margin_all(7.0)
		made.set_stylebox("panel", kind[0], box)
	made.set_type_variation(LINK, "Button")
	for look: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		made.set_stylebox(look, LINK, StyleBoxEmpty.new())
	made.set_color("font_color", LINK, SOFT_INK)
	for state: String in ["_hover", "_pressed", "_focus"]:
		made.set_color("font%s_color" % state, LINK, INK)
	made.set_font_size("font_size", LINK, roundi((SMALL_SIZE - 2) * bigger))
	made.set_type_variation(BIG_LINK, LINK)
	made.set_color("font_color", BIG_LINK, INK)
	made.set_font_size("font_size", BIG_LINK, roundi(TEXT_SIZE * bigger))


static func _add_fields(made: Theme) -> void:
	for look: String in ["normal", "focus", "read_only"]:
		made.set_stylebox(look, "LineEdit", _box("field"))
	made.set_color("font_color", "LineEdit", INK)
	made.set_color("caret_color", "LineEdit", INK)
	made.set_color("font_placeholder_color", "LineEdit", Color(INK, 0.6))
	made.set_color("selection_color", "LineEdit", SHADE)
	made.set_stylebox("panel", "PopupMenu", _box("field"))
	made.set_color("font_color", "PopupMenu", INK)
	made.set_stylebox("panel", "TabContainer", StyleBoxEmpty.new())
	made.set_stylebox("tab_selected", "TabContainer", _box("button_yes"))
	made.set_stylebox("tab_unselected", "TabContainer", _box("button"))
	made.set_stylebox("tab_hovered", "TabContainer", _box("button_over"))
	made.set_stylebox("tab_focus", "TabContainer", StyleBoxEmpty.new())
	made.set_color("font_selected_color", "TabContainer", LIGHT)
	for state: String in ["unselected", "hovered"]:
		made.set_color("font_%s_color" % state, "TabContainer", INK)


static func _add_bars(made: Theme, bigger: float) -> void:
	made.set_stylebox("background", "ProgressBar", _flat(SHADE, 5))
	made.set_stylebox("fill", "ProgressBar", _flat(LEAF, 5))
	made.set_color("font_color", "ProgressBar", INK)
	made.set_font_size("font_size", "ProgressBar", roundi((SMALL_SIZE - 2) * bigger))
	made.set_stylebox("separator", "HSeparator", _box("rule"))
	made.set_stylebox("scroll", "VScrollBar", _flat(Color(SHADE, 0.6), 4))
	for look: String in ["grabber", "grabber_highlight", "grabber_pressed"]:
		made.set_stylebox(look, "VScrollBar", _flat(SOFT_INK, 4))
	# A slider's line is as high as its box has room above and below.
	for look: Array in [
		["slider", SHADE], ["grabber_area", LEAF], ["grabber_area_highlight", LEAF]
	]:
		var line := _flat(look[1], 4)
		line.content_margin_top = 4.0
		line.content_margin_bottom = 4.0
		made.set_stylebox(look[0], "HSlider", line)
	for state: String in ["", "_hover", "_pressed", "_hover_pressed", "_focus"]:
		made.set_color("font%s_color" % state, "CheckBox", INK)
	for look: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		made.set_stylebox(look, "CheckBox", StyleBoxEmpty.new())


static func _box(name: String) -> StyleBoxTexture:
	var box := Frames.box(name)
	var room := PAPER_ROOM if name == "paper" else ROOM
	for side in 4:
		box.set_content_margin(side, box.get_content_margin(side) * room)
	return box


static func _flat(color: Color, round_corners: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(round_corners)
	box.set_content_margin_all(3)
	return box
