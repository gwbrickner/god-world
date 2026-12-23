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


func _show(sites: int, requests: int, is_open := true, more := {}) -> void:
	_column.village.more.button_pressed = is_open
	_column.ask.button_pressed = is_open
	var model := ViewModel.new()
	model.stores = {"food_store": {"food": 90, "wood": 12}}
	for i: int in more.get("goods", 0):
		model.stores["food_store"]["thing_%d" % i] = i
	if "people" in more:
		var who := []
		for i: int in more["people"]:
			var one := {"id": "p%02d" % i, "name": "Person%02d Holt" % i, "x": 0.0, "z": 0.0}
			who.append(one.merged({"family": "family%d" % (i / 4)}))
		model.apply("world_static", {"island_radius": 60.0, "places": [], "villagers": who}, 0)
		model.resources = {"forest_1": 40}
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


func _wheel_down(over: Control = _column) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_WHEEL_DOWN
	event.pressed = true
	event.factor = 1.0
	event.position = over.get_global_rect().get_center()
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
		_wheel_down(_column._asked)
	await get_tree().process_frame
	assert_lte(last.get_global_rect().end.y, _column.get_global_rect().end.y + 1.0)
	_wheel_down(_column._asked)
	assert_true(_window.is_input_handled(), "the camera doesn't zoom at the end either")


func test_thirty_people_scroll_inside_the_paper_and_the_board_stays() -> void:
	for size: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		for bigger: float in [1.0, 1.4]:
			_window.size = size
			_column.theme = Cozy.theme(bigger)
			await _show(3, 0, true, {"people": 30, "goods": 14})
			var paper := _column.village._paper.get_global_rect()
			var bar := _column.village._scroll.get_v_scroll_bar()
			assert_lte(paper.end.y, size.y - VillageColumn.ROOM_BELOW + 1.0, "%s" % size)
			assert_gt(paper.size.y, 100.0, "enough of it to read, in %s" % size)
			assert_true(bar.is_visible_in_tree())
			assert_true(paper.encloses(bar.get_global_rect()), "the bar is on the paper")
			var board := _column.village._counts_board.get_global_rect()
			var last: Button = _column.village.people._rows["p29"]
			assert_gt(last.get_global_rect().position.y, paper.end.y, "farther down at first")
			for i in 80:
				_wheel_down(_column.village._scroll)
			await get_tree().process_frame
			assert_true(paper.encloses(last.get_global_rect()), "and then one can click on them")
			assert_eq(_column.village._counts_board.get_global_rect(), board, "the board stays")
			_column.village._scroll.scroll_vertical = 0


func test_people_come_before_what_is_left_and_are_as_large() -> void:
	await _show(1, 0, true, {"people": 8})
	var village := _column.village
	assert_lt(village.people.get_global_rect().end.y, village._gather.get_global_rect().position.y)
	assert_string_contains(village.text(), "Left to gather: ")
	var row: Button = village.people._rows["p00"]
	assert_eq(row.get_theme_font_size("font_size"), village._text.get_theme_font_size("font_size"))


func test_many_goods_make_the_board_wider_and_not_higher() -> void:
	await _show(0, 0, false, {"goods": 6})
	var one := _column.village._counts_board.size
	await _show(0, 0, false, {"goods": 14})
	assert_almost_eq(_column.village._counts_board.size.y, one.y, 1.0)
	assert_gt(_column.village._counts_board.size.x, one.x)
