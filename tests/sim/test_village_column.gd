extends GutTest
## The village panel and the requests in a real window size, with little and a lot.

const Cozy := preload("res://client/cozy.gd")
const ViewModel := preload("res://client/view_model.gd")
const VillageColumn := preload("res://client/village_column.gd")

const FRAMES := 5
const TOP := 90.0  # where the speed buttons end, about

var _window: SubViewport
var _column: VillageColumn


func before_each() -> void:
	_window = add_child_autofree(SubViewport.new())
	_window.size = Vector2i(1280, 720)
	var top := VBoxContainer.new()
	top.position = Vector2(16.0, TOP)
	_column = VillageColumn.new()
	_column.theme = Cozy.theme()
	top.add_child(_column)
	_window.add_child(top)


func _show(sites: int, requests: int, is_open := true) -> void:
	_column.village.more.button_pressed = is_open
	_column.ask.button_pressed = is_open
	var model := ViewModel.new()
	model.stores = {"food_store": {"food": 90, "wood": 12}}
	for i in sites:
		var site := {"id": "s%d" % i, "label": "storehouse %d" % i, "stage_label": "walls"}
		site.merge({"progress": 0.5, "missing": {"wood": 30, "stone": 10}, "builders": []})
		model.projects.append(site)
	for i in requests:
		var asked := {"id": "p%d" % i, "kind": "building", "title": "A house", "status": "open"}
		asked["askers"] = [{"villager_id": "mira", "name": "Mira Holt"}]
		asked["can_grant"] = true
		asked.merge({"reason": "words ".repeat(26), "detail": "3 builders, 40 wood"})
		model.requests.append(asked)
	for i in FRAMES:
		_column.show_village(model)
		await get_tree().process_frame


func _wheel_down() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_WHEEL_DOWN
	event.pressed = true
	event.factor = 1.0
	event.position = _column.get_global_rect().get_center()
	event.global_position = event.position
	_window.push_input(event, true)


func test_a_little_needs_no_scrolling() -> void:
	await _show(1, 0, false)
	assert_lt(_column.size.y, 230.0)
	assert_gt(_column.size.y, 20.0)
	assert_lt(_column.size.x, 200.0, "the world beside it stays free")
	assert_eq(_column.village.total("food"), 90)


func test_requests_wait_behind_a_button() -> void:
	await _show(1, 2, false)
	assert_false(_column.requests.visible)
	assert_eq(_column.ask.text, "2 requests")
	_column.ask.button_pressed = true
	assert_true(_column.requests.visible)
	await _show(1, 0)
	assert_false(_column.ask.visible)


func test_a_lot_stays_in_the_window_and_scrolls() -> void:
	await _show(12, 8)
	assert_lte(_column.get_global_rect().end.y, 720.0 - VillageColumn.ROOM_BELOW + 1.0)
	assert_almost_eq(_column.size.x, VillageColumn.VillagePanel.WIDTH + 12.0, 1.0)
	var last: Button = _column.requests.buttons["p7"]["no"]
	assert_gt(last.get_global_rect().end.y, 720.0, "below the window at first")
	for i in 60:
		_wheel_down()
	await get_tree().process_frame
	assert_lte(last.get_global_rect().end.y, _column.get_global_rect().end.y + 1.0)
	_wheel_down()
	assert_true(_window.is_input_handled(), "the camera doesn't zoom at the end either")
