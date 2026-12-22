class_name Palette
extends RefCounted
## Every colour in the look test, read from palette.json: the ones in
## docs/art-bible.md, and the light's own.

const PATH := "res://palette.json"

var _constant: Dictionary
var _season: Dictionary


func _init(season: String) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	_constant = data["constant"].merged(data["people"]).merged(data["light"])
	_season = data["seasons"][season]


## A colour by its name. The bible allows one step lighter or darker for shading, and
## a name can ask for that: "stone-dark", "roof-light". "-deep" is two steps down, for
## iron and gaps, "-warm" is a blush, and "-straw" is sun-bleached.
func color(key: String) -> Color:
	var parts := key.split("-")
	var name := parts[0]
	var found := Color(String(_season[name] if _season.has(name) else _constant[name]))
	match parts[1] if parts.size() > 1 else "":
		"dark":
			return found.darkened(0.22)
		"deep":
			return found.darkened(0.55)
		"light":
			return found.lightened(0.22)
		"straw":
			return found.lerp(Color(String(_constant["lamplight"])), 0.34)
		"warm":
			return found.lerp(Color(String(_constant["clothes_warm"])), 0.28)
	return found
