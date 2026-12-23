extends Node3D
## Everybody who died has a few stars in the shape of what they did (#533, look/remembered.gd).
## Whoever points at them on a clear night reads who it was, and on the day of the year that they
## died their stars are the brightest.

const Cozy := preload("res://client/cozy.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const People := preload("res://client/people.gd")
const Remembered := preload("res://client/look/remembered.gd")
const ViewModel := preload("res://client/view_model.gd")

## With less of the night sky than this nobody finds a star.
const NIGHT_FROM := 0.2
const WIDE := 340.0

var _stars: Remembered
var _night := 0.0
var _shown := []
var _lately: Dictionary[String, Dictionary] = {}  # who has stars, but no grave yet
var _pointed := ""
var _layer := CanvasLayer.new()
var _name := Label.new()


func _init() -> void:
	_layer.layer = 0  # under the windows
	_name.visible = false
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name.custom_minimum_size.x = WIDE
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name.theme = Cozy.theme()
	_name.theme_type_variation = Cozy.ON_WOOD
	_name.add_theme_color_override("font_outline_color", Cozy.INK)
	_name.add_theme_constant_override("outline_size", 6)
	_layer.add_child(_name)
	add_child(_layer)


func use_library(library: ModelLibrary) -> void:
	if _stars != null:
		_stars.queue_free()
	_stars = Remembered.new(library.materials().palette)
	add_child(_stars)
	_stars.set_night(_night)
	_shown = []
	_pointed = ""
	_name.visible = false


## How much of the night sky one sees, from 0 to 1. Clouds are in it already.
func set_night(share: float) -> void:
	_night = share
	_stars.set_night(share)


## Somebody's light is on its way to their stars, which stay dark until `welcome`. Returns which way
## they are. `one` is as in Remembered.show_dead().
func expect(one: Dictionary, model: ViewModel) -> Vector3:
	_lately[one["id"]] = one
	_stars.expect(one["id"])
	_show_dead(model)
	return _stars.ways.get(one["id"], Vector3.ZERO)


func welcome(id: String) -> void:
	_stars.welcome(id)


func are_out() -> bool:
	return _night >= NIGHT_FROM


## Once a frame. `mouse` is where he points in the sky, or Vector2.INF for anything else.
func go(model: ViewModel, camera: Camera3D, mouse: Vector2) -> void:
	var date := model.date()
	var today := "%s day %d," % [date["season"], date["day"]]
	var now := [model.graves, today, model.people_version]
	if now != _shown:
		_shown = now
		_show_dead(model)
	var id := ""
	if are_out() and mouse.is_finite():
		id = _stars.at(camera, mouse)
	if id != _pointed:
		_pointed = id
		_stars.point_at(id)
		_name.text = _words_for(id, model)
	_name.visible = not id.is_empty()
	if _name.visible:
		_name.position = _stars.under(camera, id) - Vector2(WIDE / 2.0, 0.0)


func _show_dead(model: ViewModel) -> void:
	var date := model.date()
	var dead := remembered(model, "%s day %d," % [date["season"], date["day"]])
	for grave: Dictionary in model.graves:
		_lately.erase(grave["id"])
	_stars.show_dead(dead + _lately.values())


## The graves as the stars want them, the oldest first. `today` is like "summer day 3,".
static func remembered(model: ViewModel, today: String) -> Array:
	var found := []
	for grave: Dictionary in model.graves:
		var died: Dictionary = model.people.get(grave["id"], {}).get("died", {})
		var is_their_day: bool = String(died.get("date", "")).begins_with(today)
		found.append(grave.merged({"is_their_day": is_their_day}))
	# Those from the same day stay in one order, on every device.
	found.sort_custom(
		func(one: Dictionary, other: Dictionary) -> bool:
			return [one.get("tick", 0), one["id"]] < [other.get("tick", 0), other["id"]]
	)
	return found


static func _words_for(id: String, model: ViewModel) -> String:
	for grave: Dictionary in model.graves:
		if grave["id"] == id:
			return People.grave_text(grave, model)
	return model.people.get(id, {}).get("name", "")  # no grave yet
