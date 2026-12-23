extends GutTest
## The inspector in a real window size, with short and long texts.

const Cozy := preload("res://client/cozy.gd")
const Inspector := preload("res://client/inspector.gd")
const SelfTest := preload("res://client/self_test.gd")
const ViewModel := preload("res://client/view_model.gd")

const FRAMES := 5

var _window: SubViewport
var _inspector: Inspector
var _long: ViewModel


func before_each() -> void:
	_window = add_child_autofree(SubViewport.new())
	_window.size = Vector2i(1280, 720)
	_inspector = Inspector.new()
	_inspector.theme = Cozy.theme()
	_window.add_child(_inspector)
	_long = SelfTest.longest_model()


func _show(model: ViewModel) -> void:
	for i in FRAMES:
		_inspector.show_villager(model)
		await get_tree().process_frame


func _wheel_over_the_text() -> InputEventMouseButton:
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.factor = 1.0
	wheel.position = _inspector._scroll.get_global_rect().get_center()
	wheel.global_position = wheel.position
	return wheel


func test_long_texts_scroll_under_the_name_and_needs() -> void:
	await _show(_long)
	var bottom := _inspector.get_global_rect().end.y
	assert_between(_inspector.size.y, 400.0, 720.0 * Inspector.MAX_HEIGHT + 1.0)
	assert_lte(_inspector._scroll.get_global_rect().end.y, bottom)
	assert_almost_eq(_inspector.size.x, Inspector.WIDTH, 1.0)
	assert_gt(_inspector._scrolled.size.y, _inspector._scroll.size.y, "there's more to see")
	var name_at := _inspector._title.global_position
	var needs_at := _inspector._needs.global_position
	_inspector._scroll.scroll_vertical = 100
	await _show(_long)
	assert_eq(_inspector._scroll.scroll_vertical, 100, "stays where it was scrolled to")
	assert_eq(
		[_inspector._title.global_position, _inspector._needs.global_position], [name_at, needs_at]
	)
	_long.selected = "v1"
	_long.villagers["v1"].needs = _long.villagers["v0"].needs
	await _show(_long)
	assert_eq(_inspector._scroll.scroll_vertical, 0, "someone else starts at the top")


func test_a_short_text_is_shown_whole_and_the_panel_shrinks_to_it() -> void:
	await _show(_long)
	var tall := _inspector.size.y
	_long.details = {"id": "v0", "age": 60, "memories": [{"tick": 1, "text": "Woke up"}]}
	_long.people = {}
	_long.people_version += 1
	await _show(_long)
	# A long one stops at MAX_HEIGHT whatever is in it, so the button for a talk takes from its text.
	assert_lt(_inspector.size.y, tall - 50.0 + _inspector.chat.talk.size.y)
	assert_almost_eq(_inspector.size.y, _inspector.get_combined_minimum_size().y, 1.0, "no more")
	assert_almost_eq(_inspector._scroll.size.y, _inspector._scrolled.size.y, 1.0)


func test_the_limit_follows_the_window() -> void:
	_window.size = Vector2i(1920, 1080)
	await _show(_long)
	var in_large := _inspector.size.y
	assert_between(
		in_large, 720.0 * Inspector.MAX_HEIGHT + 1.0, 1080.0 * Inspector.MAX_HEIGHT + 1.0
	)
	_window.size = Vector2i(1280, 720)
	await _show(_long)
	assert_lt(_inspector.size.y, in_large)


func test_the_wheel_scrolls_the_text_and_not_the_camera() -> void:
	await _show(_long)
	_window.push_input(_wheel_over_the_text())
	await get_tree().process_frame
	assert_gt(_inspector._scroll.scroll_vertical, 0)
	assert_true(_window.is_input_handled(), "so the camera doesn't zoom")
	_inspector._scroll.scroll_vertical = 100000
	await get_tree().process_frame
	_window.push_input(_wheel_over_the_text())
	assert_true(_window.is_input_handled(), "also at the end of the text")


func test_the_self_test_finds_that_it_fits() -> void:
	var test: SelfTest = add_child_autofree(SelfTest.new("127.0.0.1:1"))
	test.set_process(false)
	assert_eq(await test.fit_problem(), "")
