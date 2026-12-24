extends GridContainer
## How loud everything is, nature, the village and the music by themselves, and whether it's quiet
## while another window is in front (#529). It's remembered in the app's settings.

const Sounds := preload("res://client/sounds.gd")

const SECTION := "sound"
const AWAY := "quiet_when_away"
const ALL := "Master"  # Godot's own name for the bus that every other one goes to
## Bus -> what it's called, in this order.
const NAMES := {
	ALL: "Sound", Sounds.NATURE: "Nature", Sounds.VILLAGE: "Village", Sounds.MUSIC: "Music"
}
const STEP := 0.05
const WIDTH := 150.0

var sliders: Dictionary[String, HSlider] = {}
var away := CheckBox.new()

var _path: String
var _is_away := false


func _init(settings_path: String) -> void:
	_path = settings_path
	columns = 2
	var settings := ConfigFile.new()
	settings.load(_path)
	for bus: String in NAMES:
		var label := Label.new()
		label.text = NAMES[bus]
		var slider := HSlider.new()
		slider.max_value = 1.0
		slider.step = STEP
		slider.custom_minimum_size.x = WIDTH
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.focus_mode = Control.FOCUS_NONE  # so the arrow keys never turn it
		slider.value = clampf(float(settings.get_value(SECTION, bus, 1.0)), 0.0, 1.0)
		slider.value_changed.connect(func(_share: float) -> void: use())
		# Not at every step of the way.
		slider.drag_ended.connect(func(_has_changed: bool) -> void: remember())
		sliders[bus] = slider
		add_child(label)
		add_child(slider)
	away.text = "Quiet in the background"
	away.focus_mode = Control.FOCUS_NONE
	away.button_pressed = bool(settings.get_value(SECTION, AWAY, true))
	away.toggled.connect(_on_away_toggled)
	add_child(Control.new())
	add_child(away)
	use()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_is_away = what == NOTIFICATION_APPLICATION_FOCUS_OUT
		use()


## Makes it as loud as it says here.
func use() -> void:
	for bus in sliders:
		var is_quiet := bus == ALL and _is_away and away.button_pressed
		Sounds.set_volume(bus, 0.0 if is_quiet else sliders[bus].value)


func remember() -> void:
	var settings := ConfigFile.new()
	settings.load(_path)
	for bus in sliders:
		settings.set_value(SECTION, bus, sliders[bus].value)
	settings.set_value(SECTION, AWAY, away.button_pressed)
	if settings.save(_path) != OK:
		push_warning("can't save how loud it is in %s" % _path)


func _on_away_toggled(_is_on: bool) -> void:
	use()
	remember()
