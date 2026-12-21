extends PanelContainer
## The panel about the selected villager: who they are, what they're doing and
## all their needs.

const ViewModel := preload("res://client/view_model.gd")

const WIDTH := 280.0

var _title := Label.new()
var _about := Label.new()
var _activity := Label.new()
var _needs := GridContainer.new()
var _bars: Dictionary[String, ProgressBar] = {}


func _init() -> void:
	visible = false
	custom_minimum_size.x = WIDTH
	var rows := VBoxContainer.new()
	add_child(rows)
	_title.add_theme_font_size_override("font_size", 22)
	_activity.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_needs.columns = 2
	for row: Control in [_title, _about, _activity, HSeparator.new(), _needs]:
		rows.add_child(row)


## Uses the snapshot for what changes and the details for the rest.
func show_villager(model: ViewModel) -> void:
	visible = model.selected in model.villagers
	if not visible:
		return
	var villager := model.villagers[model.selected]
	_title.text = villager.name
	_about.text = "%s family" % villager.family.capitalize()
	if not model.details.is_empty():
		_about.text += ", age %d" % model.details["age"]
	_activity.text = villager.activity.left(1).to_upper() + villager.activity.substr(1)
	if _bars.keys() != villager.needs.keys():
		_make_bars(villager.needs.keys())
	for need in _bars:
		_bars[need].value = villager.needs[need]


## What's on the panel, for tests.
func text() -> String:
	var lines := [_title.text, _about.text, _activity.text]
	for need in _bars:
		lines.append("%s %d" % [need, roundi(_bars[need].value)])
	return "\n".join(lines)


func _make_bars(needs: Array) -> void:
	for child in _needs.get_children():
		_needs.remove_child(child)
		child.queue_free()
	_bars.clear()
	for need: String in needs:
		var label := Label.new()
		label.text = need.capitalize()
		var bar := ProgressBar.new()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.step = 0.1
		_needs.add_child(label)
		_needs.add_child(bar)
		_bars[need] = bar
