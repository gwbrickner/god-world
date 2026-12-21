extends Node
## The PC client: shows the live world of a server and never runs one itself.
## Click a villager to inspect them, click elsewhere to close the inspector.

const CommandBox := preload("res://client/command_box.gd")
const Connection := preload("res://client/connection.gd")
const Inspector := preload("res://client/inspector.gd")
const IslandView := preload("res://client/island_view.gd")
const ProposalPanel := preload("res://client/proposal_panel.gd")
const SpeedPanel := preload("res://client/speed_panel.gd")
const VillagePanel := preload("res://client/village_panel.gd")
const ViewModel := preload("res://client/view_model.gd")

## The staging world, on the dev VM.
const DEFAULT_ADDRESS := "godworld-dev:8770"
const SETTINGS_PATH := "user://client.cfg"

const HELP := (
	"WASD fly · Q/E down, up · Shift faster · right-drag look · wheel zoom\n"
	+ "click a villager · Enter to give a command"
)

var model := ViewModel.new()
var connection := Connection.new()
var inspector := Inspector.new()
var speed_panel := SpeedPanel.new()
var command_box := CommandBox.new()
var village_panel := VillagePanel.new()
var proposal_panel := ProposalPanel.new()
var view := IslandView.new(model)

var _settings_path: String
var _status := Label.new()
var _address := LineEdit.new()
var _address_row := HBoxContainer.new()
var _asked_at_tick := -1


## An `address` given here is used for this run only. Without one, it's the last
## address typed into the window, or the staging world.
func _init(address := "", settings_path := SETTINGS_PATH) -> void:
	_settings_path = settings_path
	if address.is_empty():
		var settings := ConfigFile.new()
		settings.load(_settings_path)  # there's no file until an address is typed
		address = settings.get_value("server", "address", DEFAULT_ADDRESS)
	connection.received.connect(_on_received)
	speed_panel.chosen.connect(_on_speed_chosen)
	proposal_panel.answered.connect(_on_proposal_answered)
	command_box.given.connect(_on_command_given)
	command_box.answered.connect(_on_command_answered)
	command_box.dismissed.connect(func(id: String) -> void: model.commands.erase(id))
	if not connection.open(address):
		_status.text = '"%s" isn\'t a server address' % address
	_address.text = address


func _ready() -> void:
	add_child(view)
	add_child(_build_panels())


func _process(delta: float) -> void:
	model.advance(delta)
	connection.poll(delta)
	_ask_for_details()
	inspector.show_villager(model)
	speed_panel.show_speed(model)
	speed_panel.visible = connection.is_open()
	village_panel.show_village(model)
	village_panel.visible = connection.is_open() and not village_panel.text().is_empty()
	proposal_panel.show_proposals(model)
	proposal_panel.visible = connection.is_open()
	command_box.show_commands(model)
	command_box.visible = connection.is_open()
	_address_row.visible = not connection.is_open()
	if not connection.address.is_empty():
		_status.text = status_text()


## Escape has to be seen before the text box takes it.
func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and command_box.input.visible:
		command_box.close_input()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER] and connection.is_open():
			command_box.open()
			get_viewport().set_input_as_handled()
	if event is InputEventMouseButton and event.pressed:
		get_viewport().gui_release_focus()  # so the keys fly the camera again
		if event.button_index == MOUSE_BUTTON_LEFT:
			select(view.villager_at(event.position))


func select(villager_id: String) -> void:
	model.select(villager_id)
	_asked_at_tick = -1


func status_text() -> String:
	if connection.is_open():
		return model.time_text
	if not connection.close_reason.is_empty():
		return "Disconnected: %s" % connection.close_reason
	return "Connecting to %s…" % connection.address


## Goes to another server and remembers it for next time.
func use_address(address: String) -> void:
	if not connection.open(address):
		_status.text = '"%s" isn\'t a server address' % address
		return
	_address.release_focus()
	var settings := ConfigFile.new()
	settings.set_value("server", "address", connection.address)
	if settings.save(_settings_path) != OK:
		push_warning("can't save the server address in %s" % _settings_path)


func _on_received(type: String, body: Dictionary, tick: int) -> void:
	if type == "welcome":
		_asked_at_tick = -1
	model.apply(type, body, tick)


func _on_speed_chosen(body: Dictionary) -> void:
	get_viewport().gui_release_focus()
	if not connection.send("set_speed", body).is_empty():
		model.request_speed(body)


## Keeps the text if it couldn't be sent.
func _on_command_given(text: String) -> void:
	var body := {"text": text, "scope": model.command_scope()}
	if connection.send("command", body).is_empty():
		return
	model.dismiss_finished_commands()
	command_box.input.clear()
	command_box.close_input()


func _on_command_answered(id: String, confirmed: bool) -> void:
	var body := {"command_id": id, "confirmed": confirmed}
	if not connection.send("command_confirm", body).is_empty():
		model.answered_commands.append(id)


func _on_proposal_answered(id: String, is_approved: bool) -> void:
	var body := {"proposal_id": id, "approve": is_approved}
	if not connection.send("proposal_answer", body).is_empty():
		model.answered_proposals.append(id)


## Asks when the inspector opens and again each game minute.
func _ask_for_details() -> void:
	if model.selected.is_empty() or _asked_at_tick == model.tick or not connection.is_open():
		return
	_asked_at_tick = model.tick
	connection.send("inspect", {"villager_id": model.selected})


func _build_panels() -> CanvasLayer:
	var layer := CanvasLayer.new()
	var top := VBoxContainer.new()
	top.position = Vector2(16.0, 12.0)
	_status.add_theme_font_size_override("font_size", 20)
	_address.custom_minimum_size.x = 260.0
	_address.text_submitted.connect(use_address)
	var button := Button.new()
	button.text = "Connect"
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void: use_address(_address.text))
	_address_row.add_child(_address)
	_address_row.add_child(button)
	top.add_child(_status)
	top.add_child(_address_row)
	top.add_child(speed_panel)
	village_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	top.add_child(village_panel)
	proposal_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	top.add_child(proposal_panel)

	inspector.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	inspector.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	inspector.offset_right = -16.0
	inspector.offset_left = -16.0 - Inspector.WIDTH
	inspector.offset_top = 16.0

	var help := Label.new()
	help.text = HELP
	help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	help.grow_vertical = Control.GROW_DIRECTION_BEGIN
	help.offset_left = 16.0
	help.offset_bottom = -12.0
	command_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	command_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	command_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	command_box.offset_left = -CommandBox.WIDTH / 2.0
	command_box.offset_right = CommandBox.WIDTH / 2.0
	command_box.offset_top = -76.0
	command_box.offset_bottom = -76.0  # above the help, which it could overlap

	for text: Label in [_status, help]:
		text.add_theme_color_override("font_outline_color", Color.BLACK)
		text.add_theme_constant_override("outline_size", 6)
	for panel: Control in [top, inspector, command_box, help]:
		layer.add_child(panel)
	return layer
