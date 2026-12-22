class_name Palette
extends RefCounted
## Every colour in the look test, read from palette.json: the ones in
## docs/art-bible.md, and the light's own.

const PATH := "res://palette.json"

var _constant: Dictionary
var _season: Dictionary


func _init(season: String) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	_constant = data["constant"].merged(data["light"])
	_season = data["seasons"][season]


func color(key: String) -> Color:
	return Color(String(_season[key] if _season.has(key) else _constant[key]))
