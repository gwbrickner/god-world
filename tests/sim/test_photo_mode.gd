extends GutTest
## Taking a picture (#533). Without a screen there's nothing to take, so the tests bring a photo.

const Client := preload("res://client/client.gd")
const PhotoMode := preload("res://client/photo_mode.gd")

const SETTINGS := "user://gut_photo_client.cfg"
const FOLDER := "user://gut_photos"

var _client: Client
var _photo: PhotoMode


func before_each() -> void:
	_forget_everything()
	_client = add_child_autofree(Client.new("127.0.0.1:1", SETTINGS))
	_photo = _client.photo
	_photo.folder = FOLDER
	_client.model.time_text = "autumn day 4, year 2, 18:30"


func after_each() -> void:
	_forget_everything()


func _forget_everything() -> void:
	DirAccess.remove_absolute(SETTINGS)
	if DirAccess.dir_exists_absolute(FOLDER):
		for file in DirAccess.get_files_at(FOLDER):
			DirAccess.remove_absolute(FOLDER.path_join(file))
		DirAccess.remove_absolute(FOLDER)


func _some_photo() -> Image:
	return Image.create_empty(640, 360, false, Image.FORMAT_RGB8)


func _press(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	_photo._input(event)


func test_all_windows_and_names_go_and_come_back() -> void:
	_photo.turn_on()
	assert_false(_client._panels.visible)
	assert_true(_client.view.is_being_photographed)
	assert_true(_photo._hint.visible)
	_press("ui_cancel")
	assert_true(_client._panels.visible)
	assert_false(_client.view.is_being_photographed)
	assert_false(_photo._hint.visible)


func test_he_writes_a_line_under_it() -> void:
	_photo.turn_on()
	_photo.show_sheet(_some_photo())
	assert_true(_photo.is_writing())
	_photo.line.text = " The first bread "
	_photo.line.text_changed.emit(_photo.line.text)
	assert_eq(_photo._frame.line, "The first bread")
	assert_eq(_photo._frame.date, "Autumn, day 4, year 2")
	var sheet: Rect2 = _photo._frame.get_rect()
	var whole := Rect2(sheet.position, _photo._frame.size * _photo._frame.scale)
	assert_true(Rect2(Vector2.ZERO, _photo.page.size).encloses(whole), "all of it is in the window")
	_press("ui_cancel")
	assert_true(_photo.is_on(), "Escape first goes back to taking one")
	assert_false(_photo.is_writing())
	_press("ui_cancel")
	assert_false(_photo.is_on())


func test_it_is_saved_where_he_finds_it() -> void:
	for expected: String in ["autumn day 4 year 2.png", "autumn day 4 year 2 (2).png"]:
		_photo.turn_on()
		_photo.show_sheet(_some_photo())
		_photo.write_file(_some_photo())
		assert_false(_photo.is_on(), "he doesn't have to wait for the file")
		var until := Time.get_ticks_msec() + 5000
		while _photo._saving >= 0 and Time.get_ticks_msec() < until:
			_photo._process(0.0)
			OS.delay_msec(10)
		assert_true(FileAccess.file_exists(FOLDER.path_join(expected)), expected)
		assert_string_contains(_photo._note.text, expected)
		assert_true(_photo._note.visible)
		assert_lt(_photo._note.offset_bottom, -80.0, "above the buttons")


func test_a_click_takes_a_picture_and_selects_nobody() -> void:
	_client.model.selected = "tom"
	_photo.turn_on()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	_client._unhandled_input(click)
	assert_eq(_client.model.selected, "tom", "nothing is chosen or closed")
	assert_true(PhotoMode._is_a_click(click))
