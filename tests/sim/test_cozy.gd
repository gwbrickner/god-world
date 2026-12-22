extends GutTest
## The look of the app's windows (#454).

const Client := preload("res://client/client.gd")
const ClockSign := preload("res://client/clock_sign.gd")
const Cozy := preload("res://client/cozy.gd")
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
