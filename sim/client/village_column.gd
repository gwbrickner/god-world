extends MarginContainer
## The village's board, and what villagers ask for behind a button that says how many they are.
## Each of the two scrolls when both together don't fit in the window. The board stays.

const RequestPanel := preload("res://client/request_panel.gd")
const ViewModel := preload("res://client/view_model.gd")
const VillagePanel := preload("res://client/village_panel.gd")

## Below it, for the help text, in pixels.
const ROOM_BELOW := 70.0

var village := VillagePanel.new()
var requests := RequestPanel.new()
var ask := Button.new()  # opens and closes the requests

var _asked := ScrollContainer.new()  # the requests
var _rows := VBoxContainer.new()


func _init() -> void:
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_asked.gui_input.connect(VillagePanel.roll.bind(_asked))
	_asked.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ask.toggle_mode = true
	ask.focus_mode = Control.FOCUS_NONE
	ask.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	ask.tooltip_text = "What villagers ask you for"
	_asked.add_child(requests)
	_show_requests(false)
	ask.toggled.connect(_show_requests)
	_rows.add_child(village)
	_rows.add_child(ask)
	_rows.add_child(_asked)
	add_child(_rows)


func _show_requests(is_on: bool) -> void:
	requests.visible = is_on
	_asked.visible = is_on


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
	custom_minimum_size.x = VillagePanel.WIDTH + VillagePanel.SCROLL_BAR if is_open else 0.0
	var room := get_viewport_rect().size.y - global_position.y - ROOM_BELOW
	village.fit_board(room)
	var asked := _asked.custom_minimum_size.y if _asked.visible else 0.0
	var others := _rows.get_combined_minimum_size().y - village.shows() - asked
	room -= others
	var wanted := requests.get_combined_minimum_size().y if _asked.visible else 0.0
	# When it's too little for both, each has half, and what one doesn't need the other gets.
	var for_village := minf(village.wants(), maxf(room / 2.0, room - wanted))
	village.show_as_much_as(maxf(for_village, 0.0))
	_asked.custom_minimum_size.y = clampf(room - for_village, 0.0, wanted)
