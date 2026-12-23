extends GutTest
## The client's command box against the sim's real client server. The test plays
## the part of commands.gd, so it decides what happens to a command.

const Client := preload("res://client/client.gd")
const ClientServer := preload("res://client_server.gd")
const Content := preload("res://content.gd")
const NewWorld := preload("res://new_world.gd")
const Speed := preload("res://speed.gd")
const World := preload("res://world.gd")

const SUMMARY := "All 8 villagers walk to the well"

var _world: World
var _server: ClientServer
var _clients: Array[Client]
var _given: Array  # [text, scope]
var _answers: Array  # [command id, confirmed]


func before_each() -> void:
	_world = NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(_world), "")
	_server = ClientServer.new(1000.0, Speed.new({"idle": 15, "normal": 5, "fast": 0.8}))
	assert_eq(_server.listen(0), OK)
	_given = []
	_answers = []
	_server.command_given.connect(
		func(_w: World, _re: String, text: String, scope: Dictionary) -> void:
			_given.append([text, scope])
	)
	_server.command_confirmed.connect(
		func(id: String, confirmed: bool) -> void: _answers.append([id, confirmed])
	)
	_clients = []
	for i in 2:
		var address := "127.0.0.1:%d" % _server.port()
		_clients.append(add_child_autofree(Client.new(address, "user://no_such_file.cfg")))
	await _until(
		func() -> bool:
			return _clients.all(func(c: Client) -> bool: return c.model.villagers.size() == 8),
		"both clients showing the villagers"
	)


func _until(condition: Callable, what: String) -> void:
	var deadline := Time.get_ticks_msec() + 5000
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			fail_test("never happened: %s" % what)
			return
		await _frame()


func _frame() -> void:
	_server.poll(_world)
	await get_tree().process_frame


func _press(key: Key) -> void:
	for is_pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = is_pressed
		get_viewport().push_input(event)


func _tell(status: String, more := {}, id := "cmd-1") -> void:
	var body := {"re": "client-000002", "command_id": id, "status": status}
	_server.broadcast("command_status", body.merged(more))
	await _until(
		func() -> bool:
			return _clients.all(
				func(c: Client) -> bool:
					var now: String = c.model.commands.get(id, {}).get("status", "")
					return (
						now == status or now.is_empty() and status in ["carried_out", "cancelled"]
					)
			),
		"both clients hearing %s" % status
	)
	await _frame()


func test_typing_a_command_for_everyone() -> void:
	var box := _clients[0].command_box
	assert_true(box.open_button.visible)
	box.open_button.pressed.emit()
	await _frame()
	assert_true(box.input.has_focus())
	assert_false(box.open_button.visible)
	assert_eq(box.input.placeholder_text, "Tell everyone to…")
	box.input.text = "  go to the well "
	box.input.text_submitted.emit(box.input.text)
	assert_eq(box.input.text, "")
	assert_false(box.input.visible)
	await _until(func() -> bool: return not _given.is_empty(), "the command")
	assert_eq(_given, [["go to the well", {"all": true}]])


func test_a_selected_villager_gets_the_command() -> void:
	_clients[0].select("tom")
	await _frame()
	assert_eq(_clients[0].command_box.input.placeholder_text, "Tell Tom Holt to…")
	_clients[0].command_box.submit("go home")
	await _until(func() -> bool: return not _given.is_empty(), "the command")
	assert_eq(_given, [["go home", {"villagers": ["tom"]}]])


func test_enter_opens_the_box_and_escape_closes_it() -> void:
	_clients[1].queue_free()  # one window gets the keys
	_clients.resize(1)
	await _frame()
	var box := _clients[0].command_box
	_press(KEY_ENTER)
	assert_true(box.input.visible)
	assert_true(box.input.has_focus())
	box.input.text = "go to"
	_press(KEY_ESCAPE)
	assert_false(box.input.visible)
	assert_false(box.input.has_focus())
	_press(KEY_ENTER)
	assert_eq(box.input.text, "go to", "still there")
	box.input.text = " "
	box.submit(" ")
	assert_false(box.input.visible, "nothing to send")
	await _frame()
	assert_eq(_given, [])


func test_a_plan_shows_in_both_clients_and_one_confirms() -> void:
	await _tell("thinking")
	for client in _clients:
		assert_eq(client.command_box.text(), "The village is thinking…")
		assert_false(client.command_box.confirm.visible)
	await _tell("planned", {"summary": SUMMARY})
	for client in _clients:
		assert_eq(client.command_box.text(), SUMMARY)
		assert_true(client.command_box.confirm.visible)
		assert_true(client.command_box.cancel.visible)
	_clients[1].command_box.confirm.pressed.emit()
	await _until(func() -> bool: return not _answers.is_empty(), "the answer")
	assert_eq(_answers, [["cmd-1", true]])
	assert_false(_clients[1].command_box.confirm.visible, "no answering twice")
	await _tell("carried_out")
	for client in _clients:
		assert_eq(client.command_box.text(), "")
		assert_false(client.command_box.confirm.visible)


## Something that can't be undone: the button says what, and Enter never presses it.
func test_a_dangerous_plan_needs_a_click() -> void:
	var box: Object = _clients[0].command_box
	await _tell("planned", {"summary": "Strike down: Tom", "confirm": "Yes, Tom dies"})
	assert_eq(box.confirm.text, "Yes, Tom dies")
	assert_eq(box.confirm.focus_mode, Control.FOCUS_NONE)
	box.submit("")
	for i in 5:
		await get_tree().process_frame
	assert_eq(_answers, [])
	assert_true(box.confirm.visible, "it still waits")
	await _tell("planned", {"summary": SUMMARY})
	assert_eq(box.confirm.text, "Confirm")


func test_cancelling() -> void:
	await _tell("planned", {"summary": SUMMARY})
	_clients[0].command_box.cancel.pressed.emit()
	await _until(func() -> bool: return not _answers.is_empty(), "the answer")
	assert_eq(_answers, [["cmd-1", false]])
	await _tell("cancelled")
	assert_eq(_clients[0].command_box.text(), "")


func test_a_failure_stays_until_its_closed() -> void:
	await _tell("failed", {"detail": "the brain isn't connected"})
	var box := _clients[0].command_box
	assert_eq(box.text(), "the brain isn't connected")
	assert_true(box.close.visible)
	assert_false(box.confirm.visible)
	box.close.pressed.emit()
	await _frame()
	assert_eq(box.text(), "")
	assert_eq(_clients[1].command_box.text(), "the brain isn't connected", "only closed here")
	_clients[1].command_box.submit("try again")
	await _frame()
	assert_eq(_clients[1].command_box.text(), "", "a new command replaces it")


func test_what_did_not_work_is_shown_after_carrying_out_the_rest() -> void:
	await _tell("carried_out", {"detail": "Not everything worked: Tom can't get there"})
	assert_string_contains(_clients[0].command_box.text(), "Tom can't get there")
	assert_true(_clients[0].command_box.close.visible)


func test_who_pushed_back_is_shown_under_the_plan() -> void:
	await _tell("planned", {"summary": SUMMARY})
	await _tell("thinking")
	assert_false(_clients[1].command_box.confirm.visible, "it's too late to cancel")
	await _tell("carried_out", {"summary": SUMMARY, "detail": "Tom refused."})
	for client in _clients:
		assert_eq(client.command_box.text(), SUMMARY + "\nTom refused.")
		assert_true(client.command_box.close.visible)


func test_a_plan_comes_before_other_commands() -> void:
	await _tell("thinking", {}, "cmd-1")
	await _tell("failed", {"detail": "no"}, "cmd-2")
	await _tell("planned", {"summary": SUMMARY}, "cmd-3")
	var box := _clients[0].command_box
	assert_eq(box.text(), SUMMARY)
	box.confirm.pressed.emit()
	await _until(func() -> bool: return not _answers.is_empty(), "the answer")
	assert_eq(_answers, [["cmd-3", true]])
	await _tell("carried_out", {}, "cmd-3")
	assert_eq(box.text(), "no")
	box.close.pressed.emit()
	await _frame()
	assert_eq(box.text(), "The village is thinking…")
