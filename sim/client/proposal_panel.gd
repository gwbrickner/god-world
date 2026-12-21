extends VBoxContainer
## The buildings that villagers ask for, each with Approve and Turn down
## (docs/contracts/sim-client.md, Buildings). What it shows comes from the sim, so one
## goes away on every client once it's answered or closed.

signal answered(proposal_id: String, is_approved: bool)

const ViewModel := preload("res://client/view_model.gd")

const WIDTH := 360.0

## The buttons, by proposal id.
var approve: Dictionary[String, Button] = {}
var turn_down: Dictionary[String, Button] = {}

var _labels: Dictionary[String, Label] = {}


func _init() -> void:
	custom_minimum_size.x = WIDTH


func show_proposals(model: ViewModel) -> void:
	var ids := model.proposals.map(func(p: Dictionary) -> String: return p["id"])
	if ids != _labels.keys():
		_rebuild(ids)
	for proposal: Dictionary in model.proposals:
		var id: String = proposal["id"]
		var is_answered := id in model.answered_proposals
		_labels[id].text = _text_for(proposal, is_answered)
		approve[id].visible = not is_answered
		turn_down[id].visible = not is_answered


## What's on the panel, for tests.
func text() -> String:
	return "\n".join(_labels.values().map(func(label: Label) -> String: return label.text))


func _text_for(proposal: Dictionary, is_answered: bool) -> String:
	var near := ", near %s" % proposal["near_label"] if "near_label" in proposal else ""
	var lines := [
		"%s asks for a %s%s" % [proposal["name"], proposal["label"], near],
		'"%s"' % proposal["reason"],
		proposal["detail"],
	]
	if is_answered:
		lines.append("Telling the village…")
	return "\n".join(lines)


func _rebuild(ids: Array) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_labels.clear()
	approve.clear()
	turn_down.clear()
	for id: String in ids:
		var label := Label.new()
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_labels[id] = label
		approve[id] = _button("Approve", id, true)
		turn_down[id] = _button("Turn down", id, false)
		var buttons := HBoxContainer.new()
		buttons.add_child(approve[id])
		buttons.add_child(turn_down[id])
		var rows := VBoxContainer.new()
		rows.add_child(label)
		rows.add_child(buttons)
		var panel := PanelContainer.new()
		panel.add_child(rows)
		add_child(panel)


func _button(caption: String, id: String, is_approval: bool) -> Button:
	var button := Button.new()
	button.text = caption
	button.focus_mode = Control.FOCUS_NONE  # so Enter can't answer by accident
	button.pressed.connect(func() -> void: answered.emit(id, is_approval))
	return button
