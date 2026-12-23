extends VBoxContainer
## Everybody who lives here, by family, with what they're doing right now (#646). A click goes to
## them, and a double click goes along with them.

signal chosen(id: String)
signal followed(id: String)

const Cozy := preload("res://client/cozy.gd")
const ViewModel := preload("res://client/view_model.gd")

var _rows: Dictionary[String, Button] = {}  # by villager id
var _shown := []  # who's in it, in this order


func show_people(model: ViewModel) -> void:
	var now := in_order(model)
	if now != _shown:
		_shown = now
		_make_rows(now)
	for id in _rows:
		var villager := model.villagers[id]
		var words := "%s · %s" % [villager.name.get_slice(" ", 0), villager.activity]
		if villager.activity.is_empty():
			words = villager.name.get_slice(" ", 0)
		if _rows[id].text != words:  # setting it lays everything out again
			_rows[id].text = words
			_rows[id].tooltip_text = words  # a long one is cut off


## [family, id] for each, by the families' names and then their own.
static func in_order(model: ViewModel) -> Array:
	var found := []
	for id in model.villagers:
		found.append([model.villagers[id].family, model.villagers[id].name, id])
	found.sort()
	return found.map(func(one: Array) -> Array: return [one[0], one[2]])


func _make_rows(people: Array) -> void:
	for old in get_children():
		remove_child(old)
		old.queue_free()
	_rows.clear()
	var family := ""
	for one: Array in people:
		if one[0] != family or _rows.is_empty():
			family = one[0]
			var heading := Label.new()
			heading.text = family.capitalize()
			heading.add_theme_color_override("font_color", Cozy.SOFT_INK)
			add_child(heading)
		var row := Button.new()
		row.theme_type_variation = Cozy.BIG_LINK
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.focus_mode = Control.FOCUS_NONE
		row.gui_input.connect(_on_row_input.bind(one[1]))
		add_child(row)
		_rows[one[1]] = row


func _on_row_input(event: InputEvent, id: String) -> void:
	var button := event as InputEventMouseButton
	if button == null or not button.pressed or button.button_index != MOUSE_BUTTON_LEFT:
		return
	if button.double_click:
		followed.emit(id)
	else:
		chosen.emit(id)


## What it says, for tests.
func text() -> String:
	var lines := PackedStringArray()
	for row: Control in get_children():
		lines.append(row.get("text"))
	return "\n".join(lines)
