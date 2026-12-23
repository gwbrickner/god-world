extends MarginContainer
## The village's board, and what villagers ask for behind a button that says how many they are.
## What doesn't fit in the window scrolls.

const RequestPanel := preload("res://client/request_panel.gd")
const ViewModel := preload("res://client/view_model.gd")
const VillagePanel := preload("res://client/village_panel.gd")

## Below it, for the help text. In pixels, like the width of the scroll bar.
const ROOM_BELOW := 70.0
const SCROLL_BAR := 12.0

var village := VillagePanel.new()
var requests := RequestPanel.new()
var ask := Button.new()  # opens and closes the requests

var _scroll := ScrollContainer.new()
var _rows := VBoxContainer.new()


func _init() -> void:
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ask.toggle_mode = true
	ask.focus_mode = Control.FOCUS_NONE
	ask.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	ask.tooltip_text = "What villagers ask you for"
	requests.visible = false
	ask.toggled.connect(func(is_on: bool) -> void: requests.visible = is_on)
	_rows.add_child(village)
	_rows.add_child(ask)
	_rows.add_child(requests)
	_scroll.add_child(_rows)
	add_child(_scroll)


## The wheel over it never zooms the camera, also at the end of the list.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		accept_event()


func show_village(model: ViewModel) -> void:
	village.show_village(model)
	village.visible = not village.text().is_empty()
	requests.show_requests(model)
	var count := model.requests.size()
	ask.text = "%d request%s" % [count, "" if count == 1 else "s"]
	ask.visible = count > 0
	if count == 0:
		ask.button_pressed = false
	_fit()


## As tall as what's in it, or as the window has room for. Runs every frame, because
## text only knows its height once it's laid out.
func _fit() -> void:
	if not is_inside_tree():
		return  # no window to fit
	# Folded away it's as narrow as the board, so that the world beside it can be clicked on.
	var is_open := village.more.button_pressed or ask.button_pressed
	custom_minimum_size.x = VillagePanel.WIDTH + SCROLL_BAR if is_open else 0.0
	_scroll.custom_minimum_size.x = _rows.get_combined_minimum_size().x
	var room := get_viewport_rect().size.y - global_position.y - ROOM_BELOW
	_scroll.custom_minimum_size.y = clampf(room, 0.0, _rows.get_combined_minimum_size().y)
