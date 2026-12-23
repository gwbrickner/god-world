extends PanelContainer
## The season, the day, the weather and the time of day on one wooden sign. The whole date shows
## when the mouse is on it.

const Cozy := preload("res://client/cozy.gd")
const Daylight := preload("res://client/daylight.gd")
const Frames := preload("res://client/look/frames.gd")
const ViewModel := preload("res://client/view_model.gd")

const WEATHER := {
	"clear": "Clear",
	"cloudy": "Cloudy",
	"rain": "Rain",
	"storm": "Storm",
	"snow": "Snow",
	"drought": "Drought",
}

## Those with a sun in their picture have one with a moon.
const AT_NIGHT := {"clear": "clear_night", "cloudy": "cloudy_night"}

var _season := Cozy.icon("seasons", "summer")
var _day := Label.new()
var _weather := Cozy.icon("weather", "clear")
var _hour := Label.new()
var _shown := []


func _init() -> void:
	theme_type_variation = Cozy.SIGN
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for label: Label in [_day, _hour]:
		label.theme_type_variation = Cozy.TITLE_ON_WOOD
	for part: Control in [_season, _day, _weather, _hour]:
		row.add_child(part)
	add_child(row)


func show_time(model: ViewModel) -> void:
	var date := model.date()
	var minutes := roundi(model.hour() * 60.0)
	var kind: String = model.weather.get("kind", "")
	var now := [date["season"], date["day"], minutes, kind, model.weather.get("temperature")]
	if now == _shown:
		return
	_shown = now
	_season.texture = Frames.icon("seasons", date["season"])
	_day.text = "%s, day %d" % [String(date["season"]).capitalize(), date["day"]]
	_weather.texture = Frames.icon("weather", picture_of(kind, model.hour()))
	_weather.visible = not kind.is_empty()
	_hour.text = "%02d:%02d" % [minutes / 60, minutes % 60]
	tooltip_text = model.time_text
	if not kind.is_empty():
		tooltip_text += "\n%s, %d °C" % [WEATHER.get(kind, kind.capitalize()), now[4]]


static func picture_of(weather: String, hour: float) -> String:
	var is_night := hour < Daylight.SUNRISE or hour >= Daylight.SUNSET
	return AT_NIGHT.get(weather, weather) if is_night else weather


## What's on it, for tests.
func text() -> String:
	return "%s %s" % [_day.text, _hour.text]
