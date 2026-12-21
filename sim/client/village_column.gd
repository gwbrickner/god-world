extends MarginContainer
## The village panel with what villagers ask for below it. What doesn't fit in the
## window scrolls.

const ProposalPanel := preload("res://client/proposal_panel.gd")
const ViewModel := preload("res://client/view_model.gd")
const VillagePanel := preload("res://client/village_panel.gd")

## Below it, for the help text. In pixels, like the width of the scroll bar.
const ROOM_BELOW := 90.0
const SCROLL_BAR := 12.0

var village := VillagePanel.new()
var proposals := ProposalPanel.new()

var _scroll := ScrollContainer.new()
var _rows := VBoxContainer.new()


func _init() -> void:
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	custom_minimum_size.x = VillagePanel.WIDTH + SCROLL_BAR
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rows.add_child(village)
	_rows.add_child(proposals)
	_scroll.add_child(_rows)
	add_child(_scroll)


## The wheel over it never zooms the camera, also at the end of the list.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		accept_event()


func show_village(model: ViewModel) -> void:
	village.show_village(model)
	village.visible = not village.text().is_empty()
	proposals.show_proposals(model)
	_fit()


## As tall as what's in it, or as the window has room for. Runs every frame, because
## text only knows its height once it's laid out.
func _fit() -> void:
	if not is_inside_tree():
		return  # no window to fit
	var room := get_viewport_rect().size.y - global_position.y - ROOM_BELOW
	_scroll.custom_minimum_size.y = clampf(room, 0.0, _rows.get_combined_minimum_size().y)
