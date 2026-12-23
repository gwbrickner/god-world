extends VBoxContainer
## The god talks with the villager on the card (#332): his lines and theirs, what they're saying
## while it's still being written, and what happened in between, small and grey. If a line of his
## was a request, it shows what would be done, with yes and no. All of it is what the sim sends, so
## every client shows the same talk.

signal wanted(villager_id: String)
signal said(villager_id: String, text: String)
signal left(villager_id: String)
signal ordered(villager_id: String, line: Dictionary)
signal answered(command_id: String, confirmed: bool)
signal dismissed(command_id: String)

const Cozy := preload("res://client/cozy.gd")
const ViewModel := preload("res://client/view_model.gd")

const MAX_LENGTH := 240  # as in the chat schema
## His lines keep so far from the left, and theirs from the right.
const INDENT := 34
const BAR := 12  # room for the scroll bar

const TALK := "Talk"
const GOODBYE := "Say goodbye"
const CLOSE := "Close the talk"
const ORDER := "Make this an order"

var talk := Button.new()
var input := LineEdit.new()
var leave := Button.new()
var confirm := Button.new()
var cancel := Button.new()
var close := Button.new()

## The lines scroll in it. Whoever has the box says how tall it is.
var scroll := ScrollContainer.new()
var lines := MarginContainer.new()

var _refusal := Label.new()
var _spoken := VBoxContainer.new()
var _writing := Label.new()  # what they're saying right now
var _writing_row: Control
var _plan := PanelContainer.new()
var _plan_text := Label.new()
var _villager_id := ""
var _command_id := ""
var _wants_to_write := false  # since he pressed Talk, until there's something to write in
var _shown := []  # the lines that are there, to make new ones only when they change


func _init() -> void:
	talk.text = TALK
	talk.pressed.connect(_on_talk_pressed)
	leave.pressed.connect(func() -> void: left.emit(_villager_id))
	input.max_length = MAX_LENGTH
	input.keep_editing_on_text_submit = true
	input.text_submitted.connect(_submit)
	confirm.text = "Go ahead"
	cancel.text = "Cancel"
	close.text = "Close"
	confirm.theme_type_variation = Cozy.YES
	cancel.theme_type_variation = Cozy.NO
	Cozy.give_icon(confirm, "answers", "yes_light")
	Cozy.give_icon(cancel, "answers", "no_light")
	confirm.pressed.connect(func() -> void: answered.emit(_command_id, true))
	cancel.pressed.connect(func() -> void: answered.emit(_command_id, false))
	close.pressed.connect(func() -> void: dismissed.emit(_command_id))
	for button: Button in [talk, leave, confirm, cancel, close]:
		button.focus_mode = Control.FOCUS_NONE  # so Enter can't confirm by accident

	_refusal.theme_type_variation = Cozy.SMALL
	_refusal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_writing_row = _row_of(_writing, false)
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.add_theme_constant_override("margin_right", BAR)
	var all := VBoxContainer.new()
	all.add_child(_spoken)
	all.add_child(_writing_row)
	lines.add_child(all)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(lines)
	scroll.get_v_scroll_bar().changed.connect(_go_to_the_end)

	_plan_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	for button: Button in [confirm, cancel, close]:
		buttons.add_child(button)
	var plan := VBoxContainer.new()
	plan.add_child(_plan_text)
	plan.add_child(buttons)
	_plan.theme_type_variation = Cozy.NOTE
	_plan.add_child(plan)
	for row: Control in [talk, _refusal, scroll, _plan, input, leave]:
		add_child(row)


## Whether the talk is on the card, and not only the button for one.
func is_open() -> bool:
	return scroll.visible


## `model.selected` is somebody who lives.
func show_chat(model: ViewModel) -> void:
	if _villager_id != model.selected:
		_villager_id = model.selected
		_wants_to_write = false
		input.clear()
		if input.has_focus():
			input.release_focus()
	var is_theirs: bool = model.chat.get("villager_id", "") == _villager_id
	var is_over := "ended" in model.chat
	talk.visible = not is_theirs and model.can_chat
	_refusal.text = model.chat_refusal.get(_villager_id, "")
	_refusal.visible = talk.visible and not _refusal.text.is_empty()
	scroll.visible = is_theirs
	input.visible = is_theirs and not is_over
	leave.visible = is_theirs
	leave.text = CLOSE if is_over else GOODBYE
	_show_plan(model, is_theirs)
	if not is_theirs:
		return
	if _wants_to_write and input.is_visible_in_tree():
		_wants_to_write = false
		input.edit()  # or what he types would fly the camera
	var first_name := model.villagers[_villager_id].name.get_slice(" ", 0)
	input.placeholder_text = "Say something to %s" % first_name
	_show_lines(model)
	var so_far: String = model.chat.get("so_far", "")
	_writing_row.visible = model.chat["is_thinking"]
	_writing.text = "%s is thinking…" % first_name if so_far.is_empty() else so_far + " …"
	_writing.theme_type_variation = Cozy.SMALL if so_far.is_empty() else ""


func _on_talk_pressed() -> void:
	_wants_to_write = true
	wanted.emit(_villager_id)


func _show_lines(model: ViewModel) -> void:
	var now: Array = model.chat["lines"].duplicate()
	if "ended" in model.chat:
		now.append({"from": "note", "text": model.chat["ended"], "tick": 0})
	var wanted_now := [_villager_id, now, model.ordered_lines]
	if _shown == wanted_now:
		return
	_shown = wanted_now.duplicate(true)
	for old in _spoken.get_children():
		_spoken.remove_child(old)
		old.queue_free()
	for line: Dictionary in now:
		_spoken.add_child(_made(line, model))


func _made(line: Dictionary, model: ViewModel) -> Control:
	var label := Label.new()
	label.text = line["text"]
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if line["from"] not in ["god", "villager"]:
		label.theme_type_variation = Cozy.SMALL
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		return label
	if line["from"] == "villager":
		return _row_of(label, false)
	var parts := VBoxContainer.new()
	parts.add_theme_constant_override("separation", 0)
	parts.add_child(_row_of(label, true))
	if "asks" not in line and line not in model.ordered_lines and "ended" not in model.chat:
		parts.add_child(_order_button(line))
	return parts


## Small, because he rarely needs it: they mostly notice a request by themselves.
func _order_button(line: Dictionary) -> Button:
	var button := Button.new()
	button.text = ORDER
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_SHRINK_END
	button.theme_type_variation = Cozy.LINK
	var id := _villager_id
	button.pressed.connect(func() -> void: ordered.emit(id, line))
	return button


## His lines are on the right, on a darker paper.
static func _row_of(label: Label, is_his: bool) -> Control:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var paper := PanelContainer.new()
	paper.theme_type_variation = Cozy.HIS_LINE if is_his else Cozy.THEIR_LINE
	paper.add_child(label)
	var row := MarginContainer.new()
	row.add_theme_constant_override("margin_left" if is_his else "margin_right", INDENT)
	row.add_child(paper)
	return row


func _show_plan(model: ViewModel, is_theirs: bool) -> void:
	_command_id = model.shown_command(true) if is_theirs else ""
	var command: Dictionary = model.commands.get(_command_id, {})
	_plan.visible = not command.is_empty()
	if command.is_empty():
		return
	var status: String = command["status"]
	var is_answered := _command_id in model.answered_commands
	confirm.visible = status == "planned" and not is_answered
	cancel.visible = confirm.visible
	close.visible = status in ["failed", "carried_out"]
	var told := [command.get("summary", ""), command.get("detail", "")]
	if status == "thinking":
		told = ["Working out what you asked for…"]
	elif is_answered:
		told[1] = "Telling them…"
	_plan_text.text = "\n".join(told).strip_edges()


## The newest line is always in sight.
func _go_to_the_end() -> void:
	scroll.scroll_vertical = ceili(scroll.get_v_scroll_bar().max_value)


## It's cleared once it was sent, by whoever sends it.
func _submit(text: String) -> void:
	if not text.strip_edges().is_empty():
		said.emit(_villager_id, text.strip_edges())
