extends Node
## The PC client: shows the live world of a server and never runs one itself.
## Click a villager to inspect them, click elsewhere to close the inspector.

const ChronicleWindow := preload("res://client/chronicle_window.gd")
const ClockSign := preload("res://client/clock_sign.gd")
const CommandBox := preload("res://client/command_box.gd")
const Cozy := preload("res://client/cozy.gd")
const DepositCard := preload("res://client/deposit_card.gd")
const Deposits := preload("res://client/deposits.gd")
const Connection := preload("res://client/connection.gd")
const Graphics := preload("res://client/graphics.gd")
const Inspector := preload("res://client/inspector.gd")
const IslandView := preload("res://client/island_view.gd")
const People := preload("res://client/people.gd")
const NewsSign := preload("res://client/news_sign.gd")
const PhotoMode := preload("res://client/photo_mode.gd")
const Portraits := preload("res://client/portraits.gd")
const PowerMenu := preload("res://client/power_menu.gd")
const RecapBox := preload("res://client/recap_box.gd")
const RequestPanel := preload("res://client/request_panel.gd")
const Screen := preload("res://client/screen.gd")
const SpeedPanel := preload("res://client/speed_panel.gd")
const VillageColumn := preload("res://client/village_column.gd")
const ViewModel := preload("res://client/view_model.gd")
const Volume := preload("res://client/volume.gd")

## How often the last tick seen is written down, in real seconds. It's also written on closing.
const SAVE_SECONDS := 30.0

## The staging world, on the dev VM.
const DEFAULT_ADDRESS := "godworld-dev:8770"
const SETTINGS_PATH := "user://client.cfg"

## A right click that moves less than this puts a power away. More is looking around.
const STILL := 6.0
## A second quick click after a power does nothing, in milliseconds.
const SECOND_CLICK := 450
## Two clicks are a double click within this, in milliseconds.
const DOUBLE_CLICK := 700
## The light around a place or a person is this much wider than they are, and at least this wide.
const AROUND := 1.5
const LEAST_ROOM := 1.7

## Why a server hangs up that's older than the message.
const UNKNOWN_MESSAGE := "unknown message type"

## From every window to the edge of the app's.
const EDGE := 12.0

## How much larger all text gets with each press on the "Aa" button.
const TEXT_SIZES: Array[float] = [1.0, 1.2, 1.4]

## How the ids of the powers begin that let something fall from the sky.
const GIFTS := "gift_"

const HELP := (
	"WASD fly · Q/E down, up · Shift faster · right-drag look · wheel zoom\n"
	+ "click a villager or a grave · Enter to give a command · C for the chronicle\n"
	+ "P for the powers · F11 for a window or the whole screen · F12 for a picture\n"
	+ "Home for the village · double-click somebody to go along with them"
)

var model := ViewModel.new()
var connection := Connection.new()
var inspector := Inspector.new()
var deposit_card := DepositCard.new(Deposits.read())
var clock := ClockSign.new()
var speed_panel := SpeedPanel.new()
var command_box := CommandBox.new()
var village_column := VillageColumn.new()
var chronicle := ChronicleWindow.new()
var recap_box := RecapBox.new()
var news_sign := NewsSign.new()
var power_menu := PowerMenu.new()
var view := IslandView.new(model)
var photo := PhotoMode.new(model)
var portraits := Portraits.new(view)

## Opens a web page. A test puts its own here.
var open_page: Callable = OS.shell_open

var _settings_path: String
var _panels: CanvasLayer
var _windows: Array[Control] = []  # everything that wears the theme
var _bigger := 1.0
var _detail := Graphics.FULL
var _detail_button := Button.new()
var _chronicle_button := Button.new()
var _keys := PanelContainer.new()
var _status := Label.new()
var _address := LineEdit.new()
var _address_row := HBoxContainer.new()
var _asked_at_tick := -1
var _has_talked := false
var _clicked := ["", 0]  # whom he clicked on last, and when
var _wishes := {}  # message id -> the use_power that waits for an answer
var _used_at := -SECOND_CLICK  # when the last power was
var _dragged := 0.0  # with the right button, in pixels
var _shown_address := ""  # where the model's world is from
var _saved_seconds := 0.0  # since the last tick seen was written down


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
	village_column.requests.answered.connect(_on_request_answered)
	village_column.village.people.chosen.connect(_on_person_listed)
	village_column.village.people.followed.connect(_on_listed_followed)
	inspector.person_chosen.connect(select)
	news_sign.clicked.connect(_on_news_clicked)
	inspector.close.pressed.connect(_on_card_closed)
	deposit_card.build_chosen.connect(_on_build_chosen)
	inspector.chat.wanted.connect(_talk.bind("start"))
	inspector.chat.left.connect(_on_talk_left)
	inspector.chat.said.connect(_on_said)
	inspector.chat.ordered.connect(_on_line_ordered)
	inspector.chat.answered.connect(_on_command_answered)
	inspector.chat.dismissed.connect(func(id: String) -> void: model.commands.erase(id))
	chronicle.person_chosen.connect(select)
	recap_box.close.pressed.connect(func() -> void: model.recap = "")
	power_menu.used.connect(_on_power_used)
	command_box.given.connect(_on_command_given)
	command_box.answered.connect(_on_command_answered)
	command_box.dismissed.connect(func(id: String) -> void: model.commands.erase(id))
	if not connection.open(address):
		_status.text = '"%s" isn\'t a server address' % address
	connection.seen_tick = _seen_at(address)
	_address.text = address


func _ready() -> void:
	show_detail(Graphics.picked(OS.get_cmdline_user_args(), _settings_path))
	if _has_own_window():
		Screen.open(get_window(), _settings_path)
	add_child(view)
	add_child(portraits)
	village_column.requests.portraits = portraits
	inspector.portraits = portraits
	_panels = _build_panels()
	add_child(_panels)
	photo.turned.connect(_on_photo_mode_turned)
	add_child(photo)


func _process(delta: float) -> void:
	model.advance(delta)
	connection.poll(delta)
	_saved_seconds += delta
	if _saved_seconds >= SAVE_SECONDS:
		_write_down_seen_tick()
	if _has_talked and UNKNOWN_MESSAGE in connection.close_reason:
		model.can_chat = false  # an older server, which hangs up at what it doesn't know
	_ask_for_details()
	inspector.show_villager(model)
	deposit_card.refresh(model)
	chronicle.show_chronicle(model)
	recap_box.show_recap(model)
	# The recap stands in the same place.
	news_sign.show_news(model, delta, connection.is_open() and not recap_box.visible)
	clock.show_time(model)
	speed_panel.show_speed(model)
	for part: Control in [clock, speed_panel]:
		part.visible = connection.is_open()
	village_column.visible = connection.is_open()
	village_column.show_village(model)
	command_box.show_commands(model)
	power_menu.show_powers(model)
	power_menu.visible = connection.is_open()
	var is_over_panel := get_viewport().gui_get_hovered_control() != null
	aim_at(Vector2.INF if is_over_panel else get_viewport().get_mouse_position())
	command_box.visible = connection.is_open() and not power_menu.is_open()
	_chronicle_button.visible = connection.is_open()
	_address_row.visible = not connection.is_open()
	_status.visible = not connection.is_open()  # the sign has the time
	if not connection.address.is_empty():
		_status.text = status_text()


## Escape has to be seen before the text box takes it.
func _input(event: InputEvent) -> void:
	if _is_second_click(event):
		view.viewpoint.follow(_clicked[0], view.bodies)
		get_viewport().set_input_as_handled()
		return
	if not event.is_action_pressed("ui_cancel") or photo.is_on():
		return
	if power_menu.is_open():
		power_menu.put_away()
	elif command_box.input.visible:
		command_box.close_input()
	elif inspector.chat.input.has_focus():
		inspector.chat.input.release_focus()
	elif recap_box.visible:
		recap_box.close.pressed.emit()
	else:
		_close_the_top_one()


## Escape closes one window after the other, and the card of somebody at last.
func _close_the_top_one() -> void:
	if chronicle.visible:
		chronicle.hide()
	elif _keys.visible:
		_keys.hide()
	elif speed_panel.calendar.button_pressed:
		speed_panel.calendar.button_pressed = false
	elif village_column.ask.button_pressed:
		village_column.ask.button_pressed = false
	elif village_column.village.more.button_pressed:
		village_column.village.more.button_pressed = false
	elif deposit_card.visible:
		deposit_card.put_away()
	elif not model.selected.is_empty():
		_on_card_closed()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F12:
		if photo.is_on():
			photo.turn_off()
		elif connection.is_open():
			photo.turn_on()
	if photo.is_on():
		return  # only the camera moves
	_watch_right_button(event)
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F11 and DisplayServer.get_name() != "headless":
			Screen.switch(get_window(), _settings_path)
		if event.keycode == KEY_P and connection.is_open() and not power_menu.is_holding():
			power_menu.button.pressed.emit()
		elif power_menu.is_open():
			return
		elif event.keycode in [KEY_ENTER, KEY_KP_ENTER] and connection.is_open():
			if inspector.visible and inspector.chat.input.is_visible_in_tree():
				inspector.chat.input.edit()
			else:
				command_box.open()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_C and connection.is_open():
			chronicle.toggle()
		elif event.keycode == KEY_HOME and connection.is_open():
			view.viewpoint.go_home()
	if event is InputEventMouseButton and event.pressed:
		get_viewport().gui_release_focus()  # so the keys fly the camera again
		if event.button_index == MOUSE_BUTTON_LEFT and power_menu.is_open():
			_point_at(event.position)  # and never selects anybody
		elif Time.get_ticks_msec() - _used_at < SECOND_CLICK:
			return
		elif event.button_index == MOUSE_BUTTON_LEFT:
			var id := view.villager_at(event.position)
			_clicked = [id, Time.get_ticks_msec()]
			select(view.grave_at(event.position) if id.is_empty() else id)
			var place := view.place_at(event.position) if model.selected.is_empty() else ""
			deposit_card.open(place, model)


## The first click has chosen somebody. By the second one they've walked on, or their card has
## opened just there, and it's still for them.
func _is_second_click(event: InputEvent) -> bool:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or not click.double_click:
		return false
	if photo.is_on() or power_menu.is_open():
		return false
	if click.button_index != MOUSE_BUTTON_LEFT or _clicked[0].is_empty():
		return false
	return Time.get_ticks_msec() - _clicked[1] < DOUBLE_CLICK and model.selected == _clicked[0]


func _on_person_listed(id: String) -> void:
	select(id)
	view.viewpoint.go_to(view.room_of(id), id, view.bodies)


## To whoever asks, with what they ask for, or to where it happened.
func _on_news_clicked(entry: Dictionary) -> void:
	if entry.get("asker", "") in model.villagers:
		village_column.ask.button_pressed = true
		_on_person_listed(entry["asker"])
	elif view.room_of(entry.get("where", "")).size != Vector3.ZERO:
		view.viewpoint.go_to(view.room_of(entry["where"]), "", view.bodies)
	elif "x" in entry:
		var spot := model.on_ground(Vector2(entry["x"], entry["z"]))
		view.viewpoint.go_to(AABB(spot, Vector3.UP), "", view.bodies)


func _on_listed_followed(id: String) -> void:
	select(id)
	view.viewpoint.follow(id, view.bodies)


## A right click puts the power away, and dragging with it looks around.
func _watch_right_button(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		_dragged += event.relative.length()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed:
			_dragged = 0.0
		elif _dragged < STILL and power_menu.is_open():
			power_menu.put_away()


## Shows what the power in his hand would be for at this point on the screen.
func aim_at(at: Vector2) -> void:
	var where := _meant_at(at) if at.is_finite() else {}
	if "at" in where:
		var spot := model.on_ground(Vector2(where["at"]["x"], where["at"]["z"]))
		view.aim.mark_spot(spot, power_menu.power.get("reach", 0.0))
	elif "target" in where:
		var room := view.room_of(where["target"])
		var wide := maxf(maxf(room.size.x, room.size.z) * AROUND, LEAST_ROOM)
		view.aim.mark(room.position, Vector3(wide, room.size.y * 2.0 + 2.0, wide))
	else:
		view.aim.clear()


## What the power in his hand would be for there: {at} or {target}, or {} for nothing it could.
func _meant_at(screen_position: Vector2) -> Dictionary:
	match power_menu.power.get("needs", ""):
		PowerMenu.SPOT:
			var ground := view.ground_at(screen_position)
			if ground.is_finite():
				return {"at": {"x": snappedf(ground.x, 0.01), "z": snappedf(ground.z, 0.01)}}
		PowerMenu.VILLAGER:
			var villager := view.villager_for(screen_position)
			var those := PowerMenu.people_for(power_menu.power, model)
			if those.any(func(one: Array) -> bool: return one[2] == villager):
				return {"target": villager}
		PowerMenu.PLACE:
			var place := view.place_at(screen_position)
			var fitting := PowerMenu.places_for(power_menu.power, model)
			if fitting.any(func(one: Array) -> bool: return one[2] == place):
				return {"target": place}
	return {}


func _point_at(screen_position: Vector2) -> void:
	if not power_menu.is_holding():
		power_menu.put_away()  # the cards are open, and he clicked beside them
		return
	var where := _meant_at(screen_position)
	if not where.is_empty():
		power_menu.point(where)


func select(villager_id: String) -> void:
	if not villager_id.is_empty():
		deposit_card.put_away()
	if villager_id != model.selected and view.viewpoint != null:
		view.viewpoint.stop_waiting()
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
	_write_down_seen_tick()
	model.can_chat = true
	_has_talked = false
	connection.seen_tick = _seen_at(address)
	_address.release_focus()
	var settings := ConfigFile.new()
	settings.load(_settings_path)
	settings.set_value("server", "address", connection.address)
	if settings.save(_settings_path) != OK:
		push_warning("can't save the server address in %s" % _settings_path)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_EXIT_TREE]:
		_write_down_seen_tick()
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _has_own_window():
		Screen.remember(get_window(), _settings_path)


## Only the real app has its window the way it was left. Tests and shows have settings of their
## own, and whoever asks for a size on the command line gets that.
func _has_own_window() -> bool:
	return (
		_settings_path == SETTINGS_PATH
		and DisplayServer.get_name() != "headless"
		and not Screen.is_chosen_by(OS.get_cmdline_args())
	)


## The last tick this PC saw of the world at an address, or -1.
func _seen_at(address: String) -> int:
	var settings := ConfigFile.new()
	settings.load(_settings_path)
	return settings.get_value("seen", Connection.url_of(address).uri_encode(), -1)


func _write_down_seen_tick() -> void:
	_saved_seconds = 0.0
	if _shown_address.is_empty() or model.tick < 0:
		return
	var settings := ConfigFile.new()
	settings.load(_settings_path)
	var server := Connection.url_of(_shown_address).uri_encode()
	settings.set_value("seen", server, model.tick)
	if view.viewpoint != null and view.viewpoint.now() != Transform3D.IDENTITY:
		settings.set_value("camera", _camera_key(server, model.world_id), view.viewpoint.now())
	settings.save(_settings_path)


## Where he looked last belongs to a world. A new one at the same address opens at its own first
## view.
static func _camera_key(server: String, world_id: String) -> String:
	return "%s %s" % [server, world_id.uri_encode()]


func _on_received(type: String, body: Dictionary, tick: int) -> void:
	if type == "welcome":
		_asked_at_tick = -1
		var settings := ConfigFile.new()
		settings.load(_settings_path)
		var server := Connection.url_of(connection.address).uri_encode()
		view.viewpoint.left_at = settings.get_value(
			"camera", _camera_key(server, body.get("world_id", "")), Transform3D.IDENTITY
		)
		_wishes.clear()
		view.aim.forget()
	elif type == "build_result":
		deposit_card.hear(body, model)
		return
	elif type == "power_result":
		_on_power_result(body)
		return
	model.apply(type, body, tick)
	if type == "snapshot":
		_shown_address = connection.address


## It says so where he pointed, and nothing looks done before the sim has said it is.
func _on_power_used(wish: Dictionary) -> void:
	var id := connection.send("use_power", wish)
	if id.is_empty():
		power_menu.say("There's no connection.")
		return
	_wishes[id] = wish.duplicate()
	if wish.get("target", "") in model.villagers:
		_wishes[id]["was_ill"] = not model.villagers[wish["target"]].health.is_empty()
	_used_at = Time.get_ticks_msec()
	if "at" in wish:
		var spot := Vector2(wish["at"]["x"], wish["at"]["z"])
		view.aim.wait_for(id, func() -> Vector3: return model.on_ground(spot), true)
	elif "target" in wish:
		var last := [view.room_of(wish["target"]).position]
		view.aim.wait_for(id, func() -> Vector3: return _still_at(wish["target"], last))


## Where somebody is, or where they were when they've gone.
func _still_at(id: String, last: Array) -> Vector3:
	var room := view.room_of(id)
	if room.has_surface():
		last[0] = room.position
	return last[0]


func _on_power_result(body: Dictionary) -> void:
	if body["re"] not in _wishes:
		return  # not for anything that was done here
	var wish: Dictionary = _wishes[body["re"]]
	_wishes.erase(body["re"])
	if "at" in wish or "target" in wish:
		view.aim.say(body["re"], body["text"])
	else:
		power_menu.say(body["text"])
	if not body["done"]:
		return
	if wish["power"].begins_with(GIFTS):
		pass  # they look up once it falls (gifts.gd)
	elif "at" in wish:
		view.react_to(model.on_ground(Vector2(wish["at"]["x"], wish["at"]["z"])))
	elif "target" in wish:
		view.react_to(view.room_of(wish["target"]).position)
	if wish.get("was_ill", false):
		view.heal(wish["target"])
	elif _is_over_the_sky(wish):
		view.expect_his_weather()


## The sim doesn't say which powers change the weather, or whose weather it is. It's those that
## need nothing and ask for nothing. An omen asks for its hour.
func _is_over_the_sky(wish: Dictionary) -> bool:
	return model.powers.any(
		func(power: Dictionary) -> bool:
			return (
				power["id"] == wish["power"]
				and power["needs"] == PowerMenu.NOTHING
				and "asks" not in power
			)
	)


func _on_build_chosen(building: String, place: String) -> void:
	var id := connection.send("build_here", {"building": building, "place": place})
	deposit_card.wait_for(id, model)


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


func _talk(villager_id: String, what: String) -> void:
	connection.send("chat", {"villager_id": villager_id, "do": what})
	_has_talked = true


## Keeps the text if it couldn't be sent.
func _on_said(villager_id: String, text: String) -> void:
	var body := {"villager_id": villager_id, "do": "say", "text": text}
	if not connection.send("chat", body).is_empty():
		inspector.chat.input.clear()


## When it's over already, there's only the page to close.
func _on_talk_left(villager_id: String) -> void:
	if "ended" in model.chat:
		model.chat = {}
	else:
		_talk(villager_id, "end")


## Nobody has to stand and wait for a god who has closed their card.
func _on_card_closed() -> void:
	if model.chat.get("villager_id", "") == model.selected:
		_on_talk_left(model.selected)
	select("")


## A line that they didn't take for a request, as if he had typed it as a command to them.
func _on_line_ordered(villager_id: String, line: Dictionary) -> void:
	var body := {"text": line["text"], "scope": {"villagers": [villager_id]}}
	var id := connection.send("command", body)
	if not id.is_empty():
		model.chat_orders.append(id)
		model.ordered_lines.append(line)


## Build it also opens the issue in the browser, for the person here to submit.
func _on_request_answered(request: Dictionary, reply: String) -> void:
	var body := {"request_id": request["id"], "answer": reply}
	if connection.send("request_answer", body).is_empty():
		return
	model.answered_requests.append(request["id"])
	if reply == "build_it":
		open_page.call(RequestPanel.issue_url(request))


## Asks when the inspector opens and again each game minute.
func _ask_for_details() -> void:
	if (
		model.selected not in model.villagers
		or _asked_at_tick == model.tick
		or not connection.is_open()
	):
		return
	_asked_at_tick = model.tick
	connection.send("inspect", {"villager_id": model.selected})


func _on_photo_mode_turned(is_on: bool) -> void:
	power_menu.put_away()
	command_box.close_input()
	_panels.visible = not is_on
	view.is_being_photographed = is_on


func _build_panels() -> CanvasLayer:
	var layer := CanvasLayer.new()
	var top := VBoxContainer.new()
	top.position = Vector2(EDGE, EDGE)
	_status.theme_type_variation = Cozy.TITLE_ON_WOOD
	_status.add_theme_color_override("font_outline_color", Cozy.INK)
	_status.add_theme_constant_override("outline_size", 6)
	_address.custom_minimum_size.x = 260.0
	_address.text_submitted.connect(use_address)
	var button := Button.new()
	button.text = "Connect"
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void: use_address(_address.text))
	_address_row.add_child(_address)
	_address_row.add_child(button)
	for part: Control in [_status, _address_row, village_column]:
		top.add_child(part)

	var middle := VBoxContainer.new()
	middle.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	middle.grow_horizontal = Control.GROW_DIRECTION_BOTH
	middle.offset_top = EDGE
	clock.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	middle.add_child(clock)
	middle.add_child(speed_panel)
	middle.add_child(news_sign)

	command_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	command_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	command_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	command_box.offset_bottom = -EDGE
	for panel: Control in [
		top,
		middle,
		inspector,
		deposit_card,
		command_box,
		_build_corner(),
		chronicle,
		recap_box,
		power_menu
	]:
		_windows.append(panel)
		layer.add_child(panel)
	_windows.append(photo.page)
	var settings := ConfigFile.new()
	settings.load(_settings_path)
	show_text_bigger(settings.get_value("text", "bigger", TEXT_SIZES[0]))
	return layer


## Makes all text that much larger, until somebody changes it again.
func show_text_bigger(bigger: float) -> void:
	_bigger = bigger if bigger in TEXT_SIZES else TEXT_SIZES[0]
	var theme := Cozy.theme(_bigger)
	for window in _windows:
		window.theme = theme


func _on_text_size_pressed() -> void:
	show_text_bigger(TEXT_SIZES[(TEXT_SIZES.find(_bigger) + 1) % TEXT_SIZES.size()])
	var settings := ConfigFile.new()
	settings.load(_settings_path)
	settings.set_value("text", "bigger", _bigger)
	settings.save(_settings_path)


## Small buttons in the corner: the keys, how things look, and the chronicle.
func _build_corner() -> Control:
	var rows := VBoxContainer.new()
	rows.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	rows.grow_vertical = Control.GROW_DIRECTION_BEGIN
	rows.offset_left = EDGE
	rows.offset_bottom = -EDGE
	var help := Label.new()
	help.text = HELP
	_detail_button.tooltip_text = "Light is for weaker graphics cards"
	_detail_button.focus_mode = Control.FOCUS_NONE
	_detail_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_detail_button.pressed.connect(_on_detail_pressed)
	var page := VBoxContainer.new()
	page.add_child(help)
	page.add_child(_detail_button)
	page.add_child(Volume.new(_settings_path))
	_keys.visible = false
	_keys.add_child(page)
	var buttons := HBoxContainer.new()
	for one: Array in [
		[
			Button.new(),
			"?",
			"Keys, graphics and sound",
			func() -> void: _keys.visible = not _keys.visible
		],
		[Button.new(), "Aa", "Bigger text", _on_text_size_pressed],
		[_chronicle_button, "Chronicle", "What has happened (C)", chronicle.toggle],
	]:
		var button: Button = one[0]
		button.text = one[1]
		button.tooltip_text = one[2]
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(one[3])
		buttons.add_child(button)
	rows.add_child(_keys)
	rows.add_child(buttons)
	return rows


func show_detail(detail: String) -> void:
	_detail = detail
	_detail_button.text = "Graphics: %s" % detail
	Graphics.use(detail)
	view.thin_plants(Graphics.PLANTS[detail])
	view.thin_effects(Graphics.EFFECTS[detail])


func _on_detail_pressed() -> void:
	show_detail(Graphics.switch(_detail, _settings_path))
