extends GutTest
## Talking with a villager on their card (#332): the box by itself, and the whole client against
## the sim's client server.

const Client := preload("res://client/client.gd")
const ClientServer := preload("res://client_server.gd")
const Content := preload("res://content.gd")
const Inspector := preload("res://client/inspector.gd")
const NewWorld := preload("res://new_world.gd")
const Speed := preload("res://speed.gd")
const ViewModel := preload("res://client/view_model.gd")
const World := preload("res://world.gd")

const SETTINGS := "user://gut_chat_client.cfg"

var _model: ViewModel
var _inspector: Inspector


func before_each() -> void:
	DirAccess.remove_absolute(SETTINGS)
	_model = ViewModel.new()
	for id: String in ["mira", "tom"]:
		_model.villagers[id] = ViewModel.Villager.new()
		_model.villagers[id].name = "%s Holt" % id.capitalize()
	_model.select("mira")
	_inspector = add_child_autofree(Inspector.new())


func after_each() -> void:
	DirAccess.remove_absolute(SETTINGS)


func _line(from: String, text: String, more := {}) -> Dictionary:
	return {"from": from, "text": text, "tick": 5}.merged(more)


func _state(lines: Array, more := {}) -> void:
	var state := {"villager_id": "mira", "lines": lines, "is_thinking": false}
	_model.apply("chat_state", state.merged(more, true), 5)
	_inspector.show_villager(_model)


func _command(status: String, re: String, more := {}) -> void:
	var body := {"re": re, "command_id": "cmd-%s" % re, "status": status}
	_model.apply("command_status", body.merged(more), 5)
	_inspector.show_villager(_model)


## Everything one can read in the box.
func _text() -> String:
	var found := PackedStringArray()
	for kind: String in ["Label", "Button"]:
		for one: Control in _inspector.chat.find_children("*", kind, true, false):
			if one.is_visible_in_tree():
				found.append(one.text)
	return "\n".join(found)


func _order_buttons() -> Array:
	return _inspector.chat.find_children("*", "Button", true, false).filter(
		func(button: Button) -> bool: return button.text == _inspector.chat.ORDER
	)


func test_a_button_first_and_then_the_talk_in_place_of_the_facts() -> void:
	_inspector.show_villager(_model)
	assert_true(_inspector.chat.talk.visible)
	assert_true(_inspector._needs.visible)
	assert_false(_inspector.chat.is_open())
	watch_signals(_inspector.chat)
	_inspector.chat.talk.pressed.emit()
	assert_signal_emitted_with_parameters(_inspector.chat, "wanted", ["mira"])
	_state([_line("note", "The god woke Mira up."), _line("god", "Good morning!")])
	assert_true(_inspector.chat.is_open())
	assert_false(_inspector.chat.talk.visible)
	assert_false(_inspector._needs.visible)
	assert_string_contains(_text(), "The god woke Mira up.\nGood morning!")
	_model.select("tom")
	_inspector.show_villager(_model)
	assert_false(_inspector.chat.is_open(), "it's on Mira's card")
	assert_true(_inspector._needs.visible)


func test_he_can_write_as_soon_as_the_talk_is_open() -> void:
	_inspector.show_villager(_model)
	_inspector.chat.talk.pressed.emit()
	_state([])
	assert_true(_inspector.chat.input.has_focus(), "or his letters would fly the camera")
	_inspector.chat.input.release_focus()
	_state([_line("god", "Hello!")])
	assert_false(_inspector.chat.input.has_focus(), "only once")


func test_a_talk_from_another_device_takes_no_cursor() -> void:
	_state([_line("god", "Hello!")])
	assert_false(_inspector.chat.input.has_focus())


func test_the_answer_can_be_read_while_its_written() -> void:
	var lines := [_line("god", "How are you?")]
	_state(lines, {"is_thinking": true})
	assert_string_contains(_text(), "Mira is thinking…")
	_state(lines, {"is_thinking": true, "so_far": "I am well,"})
	assert_string_contains(_text(), "I am well, …")
	assert_false("thinking" in _text())
	_state(lines + [_line("villager", "I am well, thank you.")])
	assert_string_contains(_text(), "I am well, thank you.")
	assert_false("…" in _text())


func test_a_request_shows_its_plan_in_the_talk_and_not_in_the_command_box() -> void:
	_state([_line("god", "Please gather berries.", {"asks": true})])
	assert_eq(_order_buttons(), [], "they noticed it")
	_command("thinking", "chat-1-1")
	assert_string_contains(_text(), "Working out what you asked for…")
	_command("planned", "chat-1-1", {"summary": "Mira gathers berries."})
	assert_string_contains(_text(), "Mira gathers berries.")
	assert_eq(_model.shown_command(), "", "nowhere else")
	assert_true(_inspector.chat.confirm.is_visible_in_tree())
	watch_signals(_inspector.chat)
	_inspector.chat.cancel.pressed.emit()
	assert_signal_emitted_with_parameters(_inspector.chat, "answered", ["cmd-chat-1-1", false])
	_model.answered_commands.append("cmd-chat-1-1")
	_inspector.show_villager(_model)
	assert_false(_inspector.chat.confirm.visible, "only once")
	_model.select("tom")
	assert_eq(_model.shown_command(), "cmd-chat-1-1", "never lost when he looks elsewhere")


func test_other_commands_stay_in_the_command_box() -> void:
	_state([_line("god", "Hello!")])
	_command("planned", "client-000009", {"summary": "Everybody gathers wood."})
	assert_eq(_model.shown_command(), "cmd-client-000009")
	assert_eq(_model.shown_command(true), "")
	assert_false(_inspector.chat.confirm.is_visible_in_tree())


func test_he_can_make_a_line_an_order_himself() -> void:
	var line := _line("god", "Go to the well.")
	_state([line, _line("villager", "It's a nice well.")])
	assert_eq(_order_buttons().size(), 1, "only his own lines")
	watch_signals(_inspector.chat)
	_order_buttons()[0].pressed.emit()
	assert_signal_emitted_with_parameters(_inspector.chat, "ordered", ["mira", line])
	_model.ordered_lines.append(line)
	_model.chat_orders.append("client-000004")
	_command("planned", "client-000004", {"summary": "Mira goes to the well."})
	assert_eq(_order_buttons(), [], "only once")
	assert_string_contains(_text(), "Mira goes to the well.")


func test_when_its_over_one_can_still_read_it() -> void:
	_state([_line("god", "Hello!")], {"ended": "The talk is over."})
	assert_string_contains(_text(), "Hello!\nThe talk is over.")
	assert_false(_inspector.chat.input.visible)
	assert_eq(_inspector.chat.leave.text, _inspector.chat.CLOSE)


func test_why_a_talk_cannot_begin() -> void:
	_state([_line("god", "Hello!")])
	var no := {"villager_id": "tom", "ended": "You're talking with Mira Holt already."}
	_state([], no)
	assert_true(_inspector.chat.is_open(), "the talk with Mira goes on")
	_model.select("tom")
	_inspector.show_villager(_model)
	assert_string_contains(_text(), "You're talking with Mira Holt already.")
	assert_true(_inspector.chat.talk.visible)


func test_the_card_never_grows_out_of_the_window() -> void:
	var lines := []
	for i in 60:
		lines.append(
			_line("god" if i % 2 == 0 else "villager", "Something quite long to say. ".repeat(4))
		)
	_state(lines)
	for i in 5:
		await get_tree().process_frame
		_inspector.show_villager(_model)
	var high := _inspector.get_viewport_rect().size.y
	var rest := (
		_inspector.get_combined_minimum_size().y
		- _inspector.chat.scroll.get_combined_minimum_size().y
	)
	assert_lte(
		_inspector.get_combined_minimum_size().y, maxf(high * Inspector.MAX_TALK_HEIGHT, rest) + 1.0
	)


func test_the_whole_way_to_the_sim_and_back() -> void:
	var world := NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(world), "")
	var server := ClientServer.new(1000.0, Speed.new({"idle": 15, "normal": 5, "fast": 0.8}))
	assert_eq(server.listen(0), OK)
	var heard := []
	server.chatted.connect(
		func(_world: World, _client: ClientServer.Client, body: Dictionary) -> void:
			heard.append(body)
	)
	var orders := []
	server.command_given.connect(
		func(_world: World, _re: String, text: String, scope: Dictionary) -> void:
			orders.append([text, scope])
	)
	var client: Client = add_child_autofree(Client.new("127.0.0.1:%d" % server.port(), SETTINGS))
	var until := func(condition: Callable) -> void:
		var deadline := Time.get_ticks_msec() + 15000
		while not condition.call() and Time.get_ticks_msec() < deadline:
			server.poll(world)
			await get_tree().process_frame
		assert_true(condition.call())
	await until.call(func() -> bool: return "mira" in client.model.villagers)
	client.select("mira")
	await get_tree().process_frame
	client.inspector.chat.talk.pressed.emit()
	await until.call(func() -> bool: return heard.size() == 1)
	assert_eq(heard[0], {"villager_id": "mira", "do": "start"})
	var line := _line("god", "Go to the well.")
	var state := {"villager_id": "mira", "lines": [line], "is_thinking": false}
	server.broadcast("chat_state", state)
	await until.call(func() -> bool: return client.inspector.chat.is_open())
	client.inspector.chat.input.text = " Hello! "
	client.inspector.chat.input.text_submitted.emit(client.inspector.chat.input.text)
	await until.call(func() -> bool: return heard.size() == 2)
	assert_eq(heard[1], {"villager_id": "mira", "do": "say", "text": "Hello!"})
	assert_eq(client.inspector.chat.input.text, "")
	client.inspector.chat.ordered.emit("mira", client.model.chat["lines"][0])
	await until.call(func() -> bool: return orders.size() == 1)
	assert_eq(orders[0], ["Go to the well.", {"villagers": ["mira"]}])
	client.inspector.close.pressed.emit()
	await until.call(func() -> bool: return heard.size() == 3)
	assert_eq(heard[2], {"villager_id": "mira", "do": "end"}, "closing the card ends it")
	assert_eq(client.model.selected, "")


func test_an_older_server_has_no_talking() -> void:
	var client: Client = add_child_autofree(Client.new("127.0.0.1:1", SETTINGS))
	client._talk("mira", "start")
	client.connection._on_lost("unknown message type")
	client._process(0.0)
	assert_false(client.model.can_chat)
	_model.can_chat = false
	_inspector.show_villager(_model)
	assert_false(_inspector.chat.talk.visible)
