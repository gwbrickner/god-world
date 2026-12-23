extends GutTest
## The look of the app's windows (#454).

const Client := preload("res://client/client.gd")
const ClockSign := preload("res://client/clock_sign.gd")
const Cozy := preload("res://client/cozy.gd")
const Graphics := preload("res://client/graphics.gd")
const Screen := preload("res://client/screen.gd")
const SelfTest := preload("res://client/self_test.gd")
const ViewModel := preload("res://client/view_model.gd")

const SETTINGS := "user://gut_cozy.cfg"
const SPEED := {"mode": "normal", "until_tick": null, "until_text": null}


func before_each() -> void:
	DirAccess.remove_absolute(SETTINGS)


func after_each() -> void:
	DirAccess.remove_absolute(SETTINGS)


func _snapshot(model: ViewModel, more := {}) -> void:
	var body := {"time_text": "summer day 4, year 2, 19:40", "speed": SPEED, "villagers": []}
	model.apply("snapshot", body.merged(more, true), model.tick + 1)


func test_the_sign_says_when_it_is_and_how_the_weather_is() -> void:
	var model := ViewModel.new()
	var clock: ClockSign = autofree(ClockSign.new())
	_snapshot(model, {"minute_of_day": 1180, "weather": {"kind": "rain", "temperature": 12}})
	clock.show_time(model)
	assert_eq(clock.text(), "Summer, day 4 19:40")
	assert_string_contains(clock.tooltip_text, "year 2")
	assert_string_contains(clock.tooltip_text, "Rain, 12 °C")
	_snapshot(model)
	clock.show_time(model)
	assert_false(clock._weather.visible, "an older sim has no weather")
	_snapshot(model, {"weather": {"kind": "frogs", "temperature": 12}})
	clock.show_time(model)
	assert_string_contains(clock.tooltip_text, "Frogs")


func test_everything_wears_the_theme_and_the_text_size_is_remembered() -> void:
	var client: Client = add_child_autofree(Client.new("127.0.0.1:1", SETTINGS))
	assert_gt(client._windows.size(), 5)
	for window in client._windows:
		assert_eq(window.theme.default_font_size, Cozy.TEXT_SIZE)
	client._on_text_size_pressed()
	var bigger := client._windows[0].theme.default_font_size
	assert_gt(bigger, Cozy.TEXT_SIZE)
	var next: Client = add_child_autofree(Client.new("127.0.0.1:1", SETTINGS))
	assert_eq(next._windows[0].theme.default_font_size, bigger)
	client._on_text_size_pressed()
	client._on_text_size_pressed()
	assert_eq(client._windows[0].theme.default_font_size, Cozy.TEXT_SIZE, "round again")


func test_escape_closes_one_window_after_the_other() -> void:
	var client: Client = add_child_autofree(Client.new("127.0.0.1:1", SETTINGS))
	client.set_process(false)
	client.model.apply("welcome", {"world_id": "w", "time_text": "", "speed": SPEED}, 0)
	var who := [{"id": "tom", "name": "Tom Holt", "family": "holt"}]
	client.model.apply("world_static", {"island_radius": 60.0, "places": [], "villagers": who}, 0)
	client.select("tom")
	client.chronicle.show()
	client._keys.show()
	var column := client.village_column
	var buttons: Array[Button] = [client.speed_panel.calendar, column.ask, column.village.more]
	for button in buttons:
		button.button_pressed = true
	var open := func() -> int:
		var found := int(client.chronicle.visible) + int(client._keys.visible)
		found += buttons.filter(func(one: Button) -> bool: return one.button_pressed).size()
		return found + int(client.model.selected == "tom")
	var escape := InputEventAction.new()
	escape.action = "ui_cancel"
	escape.pressed = true
	for left in [5, 4, 3, 2, 1, 0]:
		client._input(escape)
		assert_eq(open.call(), left)
	client._input(escape)
	assert_eq(open.call(), 0, "and then nothing happens")


func test_the_self_test_leaves_his_settings_alone() -> void:
	var test: SelfTest = add_child_autofree(SelfTest.new("127.0.0.1:1"))
	assert_ne(test.client._settings_path, Client.SETTINGS_PATH)
	assert_ne(SelfTest.SETTINGS, Client.SETTINGS_PATH)


func test_the_sign_has_a_moon_at_night() -> void:
	for weather: String in ["clear", "cloudy"]:
		assert_eq(ClockSign.picture_of(weather, 12.0), weather)
		assert_eq(ClockSign.picture_of(weather, 19.9), weather, "the sun is still up")
		for hour: float in [20.0, 23.5, 0.0, 4.9]:
			var picture := ClockSign.picture_of(weather, hour)
			assert_eq(picture, weather + "_night")
			assert_true(ResourceLoader.exists("res://client/look/ui/weather/%s.svg" % picture))
	assert_eq(ClockSign.picture_of("rain", 23.0), "rain")


func test_the_open_tab_looks_different() -> void:
	var made := Cozy.theme()
	var boxes := ["tab_selected", "tab_unselected"].map(
		func(look: String) -> Texture2D: return made.get_stylebox(look, "TabContainer").texture
	)
	assert_ne(boxes[0], boxes[1])
	assert_ne(
		made.get_color("font_selected_color", "TabContainer"),
		made.get_color("font_unselected_color", "TabContainer")
	)


func test_the_app_opens_on_the_village_and_not_on_lists() -> void:
	var client: Client = add_child_autofree(Client.new("127.0.0.1:1", SETTINGS))
	var column := client.village_column
	assert_false(column.requests.visible or column.village._paper.visible)
	assert_false(client.chronicle.visible or client.inspector.visible)


func test_windows_fit_with_the_biggest_text() -> void:
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		var window: SubViewport = add_child_autofree(SubViewport.new())
		window.size = size
		var client := Client.new("127.0.0.1:1", SETTINGS)
		window.add_child(client)
		client.set_process(false)
		client.show_text_bigger(Client.TEXT_SIZES[-1])
		var model := SelfTest.longest_model()
		client.chronicle.show()
		client.command_box.open()
		for i in 5:
			client.inspector.show_villager(model)
			client.command_box.show_commands(model)
			client.clock.show_time(model)
			await get_tree().process_frame
		for part: Control in [
			client.inspector, client.command_box, client.clock, client.speed_panel, client.chronicle
		]:
			var there := part.get_global_rect()
			assert_true(Rect2(Vector2.ZERO, size).encloses(there), "%s in %s" % [there, size])
		var sign_at := client.clock.get_global_rect()
		assert_false(sign_at.intersects(client.inspector.get_global_rect()), "not on each other")


## Graeson has one of 1080 by 1920.
func test_nothing_lies_on_something_else_on_an_upright_screen() -> void:
	var window: SubViewport = add_child_autofree(SubViewport.new())
	window.size = Vector2i(1080, 1920)
	var client := Client.new("127.0.0.1:1", SETTINGS)
	window.add_child(client)
	client.set_process(false)
	var model := SelfTest.longest_model()
	client.village_column.village.more.button_pressed = true
	client.command_box.open()
	for bigger in Client.TEXT_SIZES:
		client.show_text_bigger(bigger)
		for i in 5:
			client.inspector.show_villager(model)
			client.command_box.show_commands(model)
			client.clock.show_time(model)
			client.village_column.show_village(model)
			await get_tree().process_frame
		var above: Array[Control] = [client.village_column, client.clock, client.inspector]
		var below: Array[Control] = [
			client._chronicle_button, client.command_box, client.power_menu.button
		]
		for row: Array[Control] in [above, below]:
			for i in 2:
				var ends := row[i].get_global_rect().end.x
				var next := row[i + 1].get_global_rect().position.x
				assert_lte(ends, next, "%d in text of %s" % [i, bigger])


func test_the_app_fills_the_screen_and_remembers_what_he_changes() -> void:
	var screens: Array[Rect2i] = [Rect2i(0, 0, 1920, 1040), Rect2i(1920, 0, 2560, 1400)]
	var settings := ConfigFile.new()
	var first := Screen.plan(settings, screens)
	assert_true(first[Screen.FILLS])
	assert_eq(first[Screen.SCREEN], 0)
	assert_eq(first[Screen.RECT], Rect2i(240, 130, 1440, 780), "a window, if he wants one")
	settings.set_value(Screen.SECTION, Screen.FILLS, false)
	settings.set_value(Screen.SECTION, Screen.SCREEN, 1)
	settings.set_value(Screen.SECTION, Screen.RECT, Rect2i(2000, 50, 1280, 720))
	var next := Screen.plan(settings, screens)
	assert_false(next[Screen.FILLS])
	assert_eq(next[Screen.SCREEN], 1)
	assert_eq(next[Screen.RECT], Rect2i(2000, 50, 1280, 720))
	var alone := Screen.plan(settings, screens.slice(0, 1))
	assert_eq(alone[Screen.SCREEN], 0, "the other screen is gone")
	assert_true(screens[0].encloses(alone[Screen.RECT]))


func test_a_size_on_the_command_line_wins() -> void:
	assert_true(Screen.is_chosen_by(["--path", "sim", "--resolution", "1280x720"]))
	assert_false(Screen.is_chosen_by(["--path", "sim"]))


func test_everything_is_larger_on_a_higher_screen() -> void:
	assert_eq(Screen.scale_for(Vector2i(1280, 720)), 1.0)
	assert_eq(Screen.scale_for(Vector2i(1920, 1080)), 1.25)
	assert_eq(Screen.scale_for(Vector2i(2560, 1440)), 1.75)
	assert_eq(Screen.scale_for(Vector2i(3840, 2160)), 2.5)


func test_an_upright_screen_makes_nothing_wider_than_fits() -> void:
	assert_eq(Screen.scale_for(Vector2i(1080, 1920)), 1.0)
	assert_eq(Screen.scale_for(Vector2i(1440, 2560)), 1.25)
	assert_eq(Screen.scale_for(Vector2i(2160, 3840)), 2.0)


func test_all_text_grows_with_the_button() -> void:
	var normal := Cozy.theme()
	var big := Cozy.theme(1.4)
	for kind: Array in [
		["font_size", "ProgressBar"],
		["font_size", Cozy.SMALL],
		["normal_font_size", Cozy.SMALL_LINKS],
	]:
		var before := normal.get_font_size(kind[0], kind[1])
		assert_almost_eq(big.get_font_size(kind[0], kind[1]), roundi(before * 1.4), 1, kind[1])


func test_the_graphics_button_switches_and_is_remembered() -> void:
	var client: Client = add_child_autofree(Client.new("127.0.0.1:1", SETTINGS))
	assert_eq(client._detail_button.text, "Graphics: full")
	client._detail_button.pressed.emit()
	assert_eq(client._detail_button.text, "Graphics: light")
	assert_eq(client.view._plants.thickness, 0.5)
	assert_eq(client.view._library.materials().strength("water"), 0.5)
	assert_eq(Graphics.picked([], SETTINGS), Graphics.LIGHT)
	client._detail_button.pressed.emit()
	assert_eq(client.view._plants.thickness, 1.0)
	assert_eq(Graphics.picked([], SETTINGS), Graphics.FULL)


func test_the_corner_has_the_keys_and_the_card_can_be_closed() -> void:
	var client: Client = add_child_autofree(Client.new("127.0.0.1:1", SETTINGS))
	assert_false(client._keys.visible)
	client._chronicle_button.pressed.emit()
	assert_true(client.chronicle.visible)
	client.model.selected = "mira"
	client.inspector.close.pressed.emit()
	assert_eq(client.model.selected, "")


func test_the_command_box_is_only_a_button_until_it_is_opened() -> void:
	var window: SubViewport = add_child_autofree(SubViewport.new())
	window.size = Vector2i(1920, 1080)
	var client := Client.new("127.0.0.1:1", SETTINGS)
	window.add_child(client)
	client.set_process(false)
	var model := SelfTest.longest_model()
	var box := client.command_box
	for is_open: bool in [true, false]:
		if is_open:
			box.open()
		else:
			box.close_input()
		for i in 5:
			box.show_commands(model)
			await get_tree().process_frame
	assert_lt(box.size.y, 60.0)
	assert_lt(box.size.x, 320.0)
	assert_gt(box.position.y, 1000.0, "at the bottom")


func test_a_small_window_has_small_windows_in_it() -> void:
	var window: Window = autofree(Window.new())
	window.size = Vector2i(1440, 780)
	Screen.fit(window)
	assert_eq(window.content_scale_factor, 1.0)
	window.size = Vector2i(1920, 1080)
	Screen.fit(window)
	assert_eq(window.content_scale_factor, 1.25)
