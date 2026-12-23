extends GutTest
## The PC client's speed controls: what each one sends, and what they show.

const SpeedPanel := preload("res://client/speed_panel.gd")
const ViewModel := preload("res://client/view_model.gd")

const NORMAL := {"mode": "normal", "until_tick": null, "until_text": null}
const FAST := {"mode": "fast", "until_tick": null, "until_text": null}
const UNTIL := {"mode": "fast", "until_tick": 1440, "until_text": "spring day 2, year 1, 06:00"}

var _panel: SpeedPanel
var _model: ViewModel
var _sent: Array[Dictionary]


func before_each() -> void:
	_sent = []
	_model = ViewModel.new()
	_panel = add_child_autofree(SpeedPanel.new())
	_panel.chosen.connect(func(body: Dictionary) -> void: _sent.append(body))
	_show(NORMAL, 1)


func _show(speed: Dictionary, tick: int) -> void:
	_model.apply("snapshot", {"time_text": "", "speed": speed, "villagers": []}, tick)
	_panel.show_speed(_model)


func _last() -> Dictionary:
	return _sent[-1] if not _sent.is_empty() else {}


func test_each_control_builds_its_message() -> void:
	_panel.fast.pressed.emit()
	assert_eq(_last(), {"mode": "fast"})
	_panel.morning.pressed.emit()
	assert_eq(_last(), {"mode": "fast", "until": {"next": "morning"}})
	_panel.season.pressed.emit()
	assert_eq(_last(), {"mode": "fast", "until": {"next": "season"}})
	_panel.normal.pressed.emit()
	assert_eq(_last(), {"mode": "normal"})


func test_days_stay_between_1_and_40() -> void:
	for typed: int in [0, 1, 12, 40, 99]:
		_panel.days.get_line_edit().text = str(typed)
		_panel.for_days.pressed.emit()
		assert_eq(_last(), {"mode": "fast", "until": {"days": clampi(typed, 1, 40)}})


func test_the_days_wait_behind_the_calendar() -> void:
	assert_false(_panel._slip.visible)
	_panel.calendar.button_pressed = true
	assert_true(_panel._slip.visible)
	_panel.for_days.pressed.emit()
	assert_false(_panel._slip.visible, "chosen, and put away")


func test_fast_forward_is_a_toggle() -> void:
	_show(FAST, 2)
	assert_true(_panel.fast.button_pressed)
	assert_false(_panel.normal.button_pressed)
	_panel.fast.pressed.emit()
	assert_eq(_last(), {"mode": "normal"})
	_show(UNTIL, 3)
	_panel.fast.pressed.emit()
	assert_eq(_last(), {"mode": "fast"}, "drops the end, stays fast")


func test_shows_the_speed_the_sim_reports_whoever_changed_it() -> void:
	assert_eq(SpeedPanel.text_for(_model), "Normal speed")
	assert_true(_panel.normal.button_pressed)
	_show(FAST, 2)
	assert_eq(SpeedPanel.text_for(_model), "Fast-forward")
	_show(UNTIL, 3)
	assert_eq(SpeedPanel.text_for(_model), "Fast-forward until spring day 2, year 1, 06:00")
	_show({"mode": "fast", "until_tick": 100}, 40)
	assert_eq(
		SpeedPanel.text_for(_model),
		"Fast-forward until 60 game minutes from now",
		"a server without until_text"
	)


func test_a_request_shows_until_a_snapshot_confirms_it() -> void:
	_model.request_speed({"mode": "fast", "until": {"next": "morning"}})
	assert_eq(SpeedPanel.text_for(_model), "Normal speed (fast-forward requested…)")
	_show(NORMAL, 2)
	assert_ne(_model.requested_speed, {}, "that one was already on its way")
	_show(UNTIL, 3)
	assert_eq(_model.requested_speed, {})


func test_a_request_that_someone_else_overrode_does_not_stay_forever() -> void:
	_model.request_speed({"mode": "fast"})
	_show(NORMAL, 2)
	_show(NORMAL, 3)
	assert_eq(_model.requested_speed, {})
