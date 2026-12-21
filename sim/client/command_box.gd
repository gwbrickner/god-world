extends PanelContainer
## Where Graeson types a command, reads back what the village understood, and
## confirms or cancels it (docs/contracts/sim-client.md, Commands). What it shows
## comes from the sim, so every client shows the same plan.

signal given(text: String)
signal answered(command_id: String, confirmed: bool)
signal dismissed(command_id: String)

const ViewModel := preload("res://client/view_model.gd")

const WIDTH := 520.0
const MAX_LENGTH := 500  # as in the command schema

var open_button := Button.new()
var input := LineEdit.new()
var confirm := Button.new()
var cancel := Button.new()
var close := Button.new()

var _text := Label.new()
var _shown_id := ""


func _init() -> void:
	custom_minimum_size.x = WIDTH
	open_button.text = "Give a command (Enter)"
	open_button.pressed.connect(open)
	input.max_length = MAX_LENGTH
	input.visible = false
	input.text_submitted.connect(submit)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	confirm.text = "Confirm"
	cancel.text = "Cancel"
	close.text = "Close"
	confirm.pressed.connect(func() -> void: answered.emit(_shown_id, true))
	cancel.pressed.connect(func() -> void: answered.emit(_shown_id, false))
	close.pressed.connect(func() -> void: dismissed.emit(_shown_id))
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	for button: Button in [open_button, confirm, cancel, close]:
		button.focus_mode = Control.FOCUS_NONE  # so Enter can't confirm by accident
		if button != open_button:
			buttons.add_child(button)
	var rows := VBoxContainer.new()
	for row: Control in [_text, buttons, input, open_button]:
		rows.add_child(row)
	add_child(rows)


func open() -> void:
	input.visible = true
	input.edit()


## Closes the text box. What was typed is kept unless it was sent.
func close_input() -> void:
	input.release_focus()
	input.visible = false


func submit(text: String) -> void:
	if text.strip_edges().is_empty():
		close_input()
	else:
		given.emit(text.strip_edges())


func show_commands(model: ViewModel) -> void:
	open_button.visible = not input.visible
	input.placeholder_text = "Tell %s to…" % model.addressee()
	_shown_id = model.shown_command()
	var command: Dictionary = model.commands.get(_shown_id, {})
	var status: String = command.get("status", "")
	var is_answered := _shown_id in model.answered_commands
	_text.text = _text_for(command, is_answered)
	_text.visible = not command.is_empty()
	confirm.visible = status == "planned" and not is_answered
	cancel.visible = confirm.visible
	close.visible = status in ["failed", "carried_out"]


## What's in the box, for tests.
func text() -> String:
	return _text.text


func _text_for(command: Dictionary, is_answered: bool) -> String:
	match command.get("status", ""):
		"thinking":
			return "The village is thinking…"
		"planned":
			var note := "\nTelling the village…" if is_answered else ""
			return command.get("summary", "") + note
		"failed", "carried_out":
			var lines := [command.get("summary", ""), command.get("detail", "That didn't work.")]
			return "\n".join(lines).strip_edges()
	return ""


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		accept_event()  # a click on the box isn't a click on the island
