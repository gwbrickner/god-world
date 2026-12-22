extends Node3D
## Walks through the best views by itself, with a slow camera. slideshow.cmd starts it.
## Space or the right arrow goes on, the left arrow back, Esc ends it. After the last view it
## starts again. `-- --page` puts all views on one page, shots/slideshow.jpg, and quits.

const FILE := "res://slideshow.json"
const PAGE_ARG := "--page"
const SECONDS := 6.0
const FADE_SECONDS := 0.7
const SCENES := {"look_test": "res://main.tscn", "first_day": "res://first_day.tscn"}
const SMALL_PICTURE := Vector2i(960, 540)
## Frames that stay dark after a scene is built, while the graphics card gets ready.
const DARK_FRAMES := 24

var _slides: Array = JSON.parse_string(FileAccess.get_file_as_string(FILE))
var _shown := -1
var _time := 0.0
var _waiting := 0
var _changed := false
var _world: Node3D
var _camera := Camera3D.new()
var _dark := ColorRect.new()
var _title := Label.new()
var _hint := Label.new()


func _ready() -> void:
	add_child(_camera)
	_camera.far = 1200.0
	var layer := CanvasLayer.new()
	add_child(layer)
	for label: Label in [_title, _hint]:
		label.add_theme_color_override("font_outline_color", Color("#2E1F1A"))
		label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		label.grow_vertical = Control.GROW_DIRECTION_BEGIN
		label.offset_left = 48.0
		layer.add_child(label)
	_title.add_theme_font_size_override("font_size", 40)
	_title.add_theme_constant_override("outline_size", 12)
	_title.offset_bottom = -64.0
	_hint.add_theme_font_size_override("font_size", 20)
	_hint.add_theme_constant_override("outline_size", 7)
	_hint.offset_bottom = -34.0
	_hint.text = "Arrow keys: next and back.  Esc: end."
	_dark.color = Color.BLACK
	_dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_dark)
	if DisplayServer.get_name() == "headless":
		for i in _slides.size():
			_show(i)
		print("slideshow: ready")
		return
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	if PAGE_ARG in OS.get_cmdline_user_args():
		set_process(false)
		_take_page()
		return
	_show(0)


func _process(delta: float) -> void:
	if _waiting > 0:
		_waiting -= 1
		return
	_time += minf(delta, 0.05)
	var length := SECONDS + FADE_SECONDS
	_dark.color.a = maxf(1.0 - _time / FADE_SECONDS, (_time - SECONDS) / FADE_SECONDS)
	_move(_time / length)
	if _time > length:
		_show((_shown + 1) % _slides.size())


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_ESCAPE:
			get_tree().quit()
		KEY_RIGHT, KEY_SPACE:
			_show((_shown + 1) % _slides.size())
		KEY_LEFT:
			_show(posmod(_shown - 1, _slides.size()))


## Slides in the same place share one world, so only a new place has to be built.
func _show(number: int) -> void:
	var slide: Dictionary = _slides[number]
	var before: Dictionary = _slides[_shown] if _shown >= 0 else {}
	var same_place: bool = (
		before.get("scene") == slide["scene"] and before["arguments"] == slide["arguments"]
	)
	if not same_place or before.has("then"):
		if _world:
			_world.free()
		_world = (load(SCENES[slide["scene"]]) as PackedScene).instantiate()
		if slide["scene"] == "look_test":
			_world.arguments = PackedStringArray(slide["arguments"])
		add_child(_world)
		_waiting = DARK_FRAMES
	_shown = number
	_time = 0.0
	_changed = false
	_dark.color.a = 1.0
	_title.text = slide["title"]
	_hint.visible = number == 0
	_camera.make_current()
	_move(0.0)


## How far along this slide the camera is, 0 to 1. Halfway some slides change their season.
func _move(along: float) -> void:
	var slide: Dictionary = _slides[_shown]
	var from: Array = slide["from"]
	var to: Array = slide["to"]
	var t := lerpf(along, smoothstep(0.0, 1.0, along), 0.6)
	var now: Array[float] = []
	for i in from.size():
		now.append(lerpf(from[i], to[i], t))
	_camera.look_at_from_position(Vector3(now[0], now[1], now[2]), Vector3(now[3], now[4], now[5]))
	_camera.fov = now[6]
	if slide.has("then") and along > 0.3 and not _changed:
		_changed = true
		var look: Array = slide["then"]
		_world.change_look(look[0], look[1], look[2])


func _take_page() -> void:
	DisplayServer.window_set_size(SMALL_PICTURE)
	_dark.visible = false
	_hint.modulate.a = 0.0
	var rows := ceili(_slides.size() / 2.0)
	var page := Image.create_empty(
		SMALL_PICTURE.x * 2, SMALL_PICTURE.y * rows, false, Image.FORMAT_RGB8
	)
	for i in _slides.size():
		var started := Time.get_ticks_msec()
		_show(i)
		print("%s: ready in %d ms" % [_slides[i]["title"], Time.get_ticks_msec() - started])
		_move(0.5)
		var frames := 200 if _slides[i].has("then") else 16
		for frame in frames:
			await RenderingServer.frame_post_draw
		var picture := get_viewport().get_texture().get_image()
		picture.convert(Image.FORMAT_RGB8)
		picture.resize(SMALL_PICTURE.x, SMALL_PICTURE.y, Image.INTERPOLATE_LANCZOS)
		page.blit_rect(
			picture, Rect2i(Vector2i.ZERO, SMALL_PICTURE), Vector2i(i % 2, i / 2) * SMALL_PICTURE
		)
	page.save_jpg(ProjectSettings.globalize_path("res://shots/slideshow.jpg"), 0.85)
	get_tree().quit()
