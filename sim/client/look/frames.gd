extends RefCounted
## The app's window parts, ready for a Theme or for one control. ui/draw.py draws them.
##   panel.add_theme_stylebox_override("panel", Frames.box("paper"))
##   button.icon = Frames.icon("items", "food")

const FILE := "res://client/look/ui/frames.json"

static var _data := {}


## A frame that stretches: paper, note, board, sign, ribbon, field, rule or button, button_yes and
## button_no, those three also with _over, _down and _off.
static func box(name: String) -> StyleBoxTexture:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	var about: Dictionary = _data[name]
	var frame := StyleBoxTexture.new()
	frame.texture = load("res://client/look/ui/frames/%s.svg" % name)
	for side in 4:
		frame.set_texture_margin(side, about["keeps"][side])
		frame.set_content_margin(side, about["inside"][side])
	if about.get("repeats", false):
		frame.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	return frame


## All four looks of a button at once.
static func dress(button: Button, name := "button") -> void:
	for look: Array in [
		["normal", ""], ["hover", "_over"], ["pressed", "_down"], ["disabled", "_off"]
	]:
		button.add_theme_stylebox_override(look[0], box(name + look[1]))


## One that doesn't stretch: seal, pin, ring, behind or other.
static func part(name: String) -> Texture2D:
	return load("res://client/look/ui/frames/%s.svg" % name)


## `kind` is items, jobs, seasons, weather, answers or speeds, and `id` is what content calls it.
## What has no icon yet gets a plain sack.
static func icon(kind: String, id: String) -> Texture2D:
	var path := "res://client/look/ui/%s/%s.svg" % [kind, id]
	return load(path) if ResourceLoader.exists(path) else part("other")


## A picture from Portrait in its wooden ring, `wide` pixels wide and a little higher.
static func face(portrait: Texture2D, wide: float) -> Control:
	var both := Control.new()
	var ring := part("ring")
	var size := ring.get_size() * wide / ring.get_width()
	both.custom_minimum_size = size
	# The hole's middle is as far from the top as from the left, and it's 122 of the 160 wide.
	var hole := Rect2(Vector2.ONE * wide * 19.0 / 160.0, Vector2.ONE * wide * 122.0 / 160.0)
	for layer: Array in [[portrait, hole], [ring, Rect2(Vector2.ZERO, size)]]:
		var picture := TextureRect.new()
		picture.texture = layer[0]
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		picture.position = layer[1].position
		picture.size = layer[1].size
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		both.add_child(picture)
	return both
