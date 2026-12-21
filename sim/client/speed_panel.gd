extends VBoxContainer
## Shows how fast the world runs, and asks for another speed (decision 0016).
## What it shows always comes from the sim, so other clients' changes show too.

## A `set_speed` body to send.
signal chosen(body: Dictionary)

const ViewModel := preload("res://client/view_model.gd")

const MAX_DAYS := 40

var normal := Button.new()
var fast := Button.new()
var morning := Button.new()
var season := Button.new()
var days := SpinBox.new()
var for_days := Button.new()

var _label := Label.new()
var _is_fast_toggled := false


func _init() -> void:
	normal.text = "Normal"
	fast.text = "Fast-forward"
	fast.tooltip_text = "Stays on until you turn it off"
	morning.text = "Until morning"
	season.text = "Until next season"
	for_days.text = "Days"
	days.min_value = 1
	days.max_value = MAX_DAYS
	days.value = 1
	normal.toggle_mode = true
	fast.toggle_mode = true
	normal.pressed.connect(func() -> void: chosen.emit({"mode": "normal"}))
	fast.pressed.connect(_on_fast_pressed)
	morning.pressed.connect(_choose_until.bind({"next": "morning"}))
	season.pressed.connect(_choose_until.bind({"next": "season"}))
	for_days.pressed.connect(_on_days_pressed)
	var buttons := HBoxContainer.new()
	for control: Control in [normal, fast, morning, season, days, for_days]:
		if control is Button:
			control.focus_mode = Control.FOCUS_NONE
		buttons.add_child(control)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 6)
	add_child(_label)
	add_child(buttons)


func show_speed(model: ViewModel) -> void:
	_is_fast_toggled = model.speed["mode"] == "fast" and model.speed["until_tick"] == null
	normal.set_pressed_no_signal(model.speed["mode"] == "normal")
	fast.set_pressed_no_signal(_is_fast_toggled)
	_label.text = text_for(model)


## For example "Fast-forward until spring day 2, year 1, 06:00".
static func text_for(model: ViewModel) -> String:
	var text := {"idle": "Idle", "normal": "Normal speed", "fast": "Fast-forward"}
	var line: String = text[model.speed["mode"]]
	if model.speed["until_tick"] != null:
		# An older server doesn't send the date.
		var minutes := int(model.speed["until_tick"]) - model.tick
		var fallback := "%d game minutes from now" % maxi(minutes, 0)
		var until: Variant = model.speed.get("until_text")
		line += " until %s" % (fallback if until == null else until)
	if not model.requested_speed.is_empty():
		line += " (%s requested…)" % text[model.requested_speed["mode"]].to_lower()
	return line


## Turns a fast-forward without an end off, and anything else into one.
func _on_fast_pressed() -> void:
	chosen.emit({"mode": "normal" if _is_fast_toggled else "fast"})


func _on_days_pressed() -> void:
	days.apply()  # what's typed counts, even without pressing Enter
	_choose_until({"days": int(days.value)})


func _choose_until(until: Dictionary) -> void:
	chosen.emit({"mode": "fast", "until": until})
