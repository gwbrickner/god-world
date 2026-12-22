extends PanelContainer
## "While you were away": what the brain wrote about the time since this PC last saw the world.
## Stays until it's closed.

const Cozy := preload("res://client/cozy.gd")
const ViewModel := preload("res://client/view_model.gd")

const WIDTH := 440.0
const TITLE := "While you were away"

var close := Button.new()

var _text := Label.new()


func _init() -> void:
	visible = false
	custom_minimum_size.x = WIDTH
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	offset_left = -WIDTH / 2.0
	offset_right = WIDTH / 2.0
	offset_top = 120.0  # below the time and the speeds
	var title := Label.new()
	title.text = TITLE
	title.theme_type_variation = Cozy.TITLE
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	close.text = "Close"
	close.focus_mode = Control.FOCUS_NONE
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	var rows := VBoxContainer.new()
	for row: Control in [title, _text, close]:
		rows.add_child(row)
	add_child(rows)


func show_recap(model: ViewModel) -> void:
	visible = not model.recap.is_empty()
	_text.text = model.recap


func text() -> String:
	return _text.text
