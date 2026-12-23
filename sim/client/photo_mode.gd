extends CanvasLayer
## Taking a picture (#533): all windows go, the camera stays free, and what he takes gets the
## artist's sheet of parchment with a line of his and the village's date (look/photo_frame.gd).
## It's saved as a PNG in his Pictures folder.

## All windows go, or come back.
signal turned(is_on: bool)

const Cozy := preload("res://client/cozy.gd")
const DaysAfter := preload("res://client/days_after.gd")
const Names := preload("res://client/names.gd")
const PhotoFrame := preload("res://client/look/photo_frame.gd")
const ViewModel := preload("res://client/view_model.gd")

const HINT := "Enter or a click takes the picture · Escape goes back"
const LONGEST_LINE := 80
const FOLDER := "god-world"
## The sheet takes this much of the window while he writes, and the note stays so long.
const SHARE := 0.76
const NOTE_SECONDS := 8.0
const NOTE_UP := 96.0

## Where pictures go. A test puts its own here.
var folder := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES).path_join(FOLDER)
var line := LineEdit.new()
var save := Button.new()
var again := Button.new()
var close := Button.new()
## Wears the theme.
var page := Control.new()

var _model: ViewModel
var _hint := Label.new()
var _behind := ColorRect.new()
var _desk := Control.new()  # what he writes on: the sheet, the line and the buttons
var _frame: PhotoFrame
var _note := Label.new()
var _note_for := 0.0
var _is_on := false
var _is_busy := false
var _saving := -1  # the task that writes the file
var _path := ""


func _init(model: ViewModel) -> void:
	_model = model
	layer = 2  # over the windows, which come back underneath
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(page)
	for label: Label in [_hint, _note]:
		label.theme_type_variation = Cozy.ON_WOOD
		label.add_theme_color_override("font_outline_color", Cozy.INK)
		label.add_theme_constant_override("outline_size", 6)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		label.grow_vertical = Control.GROW_DIRECTION_BEGIN
		label.offset_bottom = -18.0
		label.visible = false
		page.add_child(label)
	_note.offset_bottom = -NOTE_UP  # the buttons at the bottom are back by then
	_hint.text = HINT
	_desk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_desk.visible = false
	_behind.color = Color(Cozy.INK, 0.6)
	_behind.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_desk.add_child(_behind)
	_desk.add_child(_build_row())
	page.add_child(_desk)


func _build_row() -> Control:
	line.max_length = LONGEST_LINE
	line.placeholder_text = "A line under it"
	line.custom_minimum_size.x = 380.0
	line.text_changed.connect(func(_text: String) -> void: _write())
	line.text_submitted.connect(func(_text: String) -> void: keep())
	save.text = "Save"
	save.theme_type_variation = Cozy.YES
	save.pressed.connect(keep)
	again.text = "Another one"
	again.pressed.connect(_aim)
	close.text = "Close"
	close.pressed.connect(turn_off)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(line)
	for button: Button in [save, again, close]:
		button.focus_mode = Control.FOCUS_NONE
		row.add_child(button)
	row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	row.offset_bottom = -24.0
	return row


func is_on() -> bool:
	return _is_on


## Whether the picture is taken and he writes under it.
func is_writing() -> bool:
	return _desk.visible


func turn_on() -> void:
	if _is_on:
		return
	_is_on = true
	_note.visible = false
	turned.emit(true)
	_aim()


func turn_off() -> void:
	if not _is_on or _is_busy:
		return
	_is_on = false
	_hint.visible = false
	_put_sheet_away()
	turned.emit(false)


func _aim() -> void:
	_put_sheet_away()
	_hint.visible = true


func _put_sheet_away() -> void:
	_desk.visible = false
	line.release_focus()
	if _frame != null:
		_frame.queue_free()
		_frame = null


## Takes what's on the screen, without a word on it.
func take() -> void:
	if not _is_on or _is_busy or is_writing():
		return
	_is_busy = true
	_hint.visible = false
	await RenderingServer.frame_post_draw  # one that still has the hint
	await RenderingServer.frame_post_draw
	var photo := get_viewport().get_texture().get_image()
	_is_busy = false
	show_sheet(photo)


func show_sheet(photo: Image) -> void:
	_frame = PhotoFrame.new(load("res://client/fonts/im_fell_english.ttf"))
	_frame.show_photo(photo, _model.date()["season"])
	_desk.add_child(_frame)
	_desk.move_child(_frame, 1)
	line.clear()
	_write()
	_desk.visible = true
	line.grab_focus.call_deferred()
	_fit()


func _write() -> void:
	_frame.write(line.text.strip_edges(), date_text(_model))


## "Autumn, day 4, year 2".
static func date_text(model: ViewModel) -> String:
	var date := model.date()
	var year := DaysAfter.year_in(model.time_text)
	return "%s, day %d, year %d" % [Names.capital(date["season"]), date["day"], year]


## The sheet as large as there's room for above the line.
func _fit() -> void:
	var room := page.size * Vector2(0.94, SHARE)
	var share := minf(room.x / _frame.size.x, room.y / _frame.size.y)
	_frame.scale = Vector2.ONE * share
	_frame.position = Vector2(
		(page.size.x - _frame.size.x * share) / 2.0,
		page.size.y * (SHARE + 0.04) - _frame.size.y * share
	)


func keep() -> void:
	if _frame == null or _is_busy or _saving >= 0:
		return
	_is_busy = true
	_frame.scale = Vector2.ONE  # as large as the photo, and not as in the window
	_frame.position = Vector2.ZERO
	var picture: Image = await _frame.picture(self)
	_is_busy = false
	write_file(picture)


## The file is written on the side, because that takes nearly half a second.
func write_file(picture: Image) -> void:
	_path = free_path(folder, date_text(_model))
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		_say("The picture can't be saved in %s" % folder)
		return
	_saving = WorkerThreadPool.add_task(func() -> void: picture.save_png(_path))
	turn_off()


## A name that no picture has yet: the date, and a number from the second one of a day on.
static func free_path(where: String, date: String) -> String:
	var name := date.replace(",", "").to_lower()
	var path := where.path_join(name + ".png")
	var number := 2
	while FileAccess.file_exists(path):
		path = where.path_join("%s (%d).png" % [name, number])
		number += 1
	return path


func _process(delta: float) -> void:
	if _saving >= 0 and WorkerThreadPool.is_task_completed(_saving):
		WorkerThreadPool.wait_for_task_completion(_saving)
		_saving = -1
		var is_there := FileAccess.file_exists(_path)
		_say("Saved: %s" % _path if is_there else "The picture couldn't be saved: %s" % _path)
	if _note.visible:
		_note_for -= delta
		_note.visible = _note_for > 0.0
	if _frame != null and not _is_busy:
		_fit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _saving >= 0:
		WorkerThreadPool.wait_for_task_completion(_saving)


func _say(words: String) -> void:
	_note.text = words
	_note.visible = true
	_note_for = NOTE_SECONDS


## Before the windows see it: only while it's on. Everything else still flies the camera.
func _input(event: InputEvent) -> void:
	if not _is_on:
		return
	if event.is_action_pressed("ui_cancel"):
		if is_writing():
			_aim()
		else:
			turn_off()
		get_viewport().set_input_as_handled()
	elif is_writing():
		return
	elif event.is_action_pressed("ui_accept") or _is_a_click(event):
		take()
		get_viewport().set_input_as_handled()


static func _is_a_click(event: InputEvent) -> bool:
	var button := event as InputEventMouseButton
	return button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT
