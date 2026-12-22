class_name Palette
extends RefCounted
## Every colour in the look test, read from palette.json: the ones in
## docs/art-bible.md, and the light's own.

## Old straw goes grey, which is no shade of new straw: how much timber there is in the stone.
const WEATHERED := {"roof-deep": 0.46, "roof-warm": 0.30}
const PATH := "res://palette.json"

## Every colour by name, in the order the palette texture has them.
var order: PackedStringArray

var _constant: Dictionary
var _hours: Dictionary
var _season := {}


func _init(season: String) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	_constant = data["constant"].merged(data["people"]).merged(data["weather"])
	order = PackedStringArray(data["order"])
	_hours = data["hours"]
	# Vegetables, moss and window boxes stay green all year.
	_constant["green"] = data["seasons"]["summer"]["second_leaf"]
	for key: String in data["seasons"][season]:
		_season[key] = Color(String(data["seasons"][season][key]))
	# Winter has no second leaf. While the last ones drop, they're the colour of the first.
	if not _season.has("second_leaf"):
		_season["second_leaf"] = _season["leaves"]


func season_colors() -> Dictionary:
	return _season.duplicate()


## The roof in golden straw instead of orange, to compare the two.
func use_golden_roof() -> void:
	_constant["roof"] = "#DDA94A"
	_constant["roof_edge"] = "#A9742C"


## Take the season's colours from a blend of two seasons.
func use_season(colors: Dictionary) -> void:
	for key: String in _season:
		_season[key] = colors[key]


## The light of an hour: its sun, the shade from above and below, and its sky.
func hour_color(hour: String, key: String) -> Color:
	return Color(String(_hours[hour][key]))


## A colour by its name. The bible allows one step lighter or darker for shading, and
## a name can ask for that: "stone-dark", "roof-light". "-deep" is two steps down, for
## iron and gaps, "-warm" is a blush, and "-straw" is sun-bleached.
func color(key: String) -> Color:
	if key in WEATHERED:
		return color("stone").lerp(color("timber"), WEATHERED[key])
	var parts := key.split("-")
	var name := parts[0]
	var found: Color = _season[name] if _season.has(name) else Color(String(_constant[name]))
	match parts[1] if parts.size() > 1 else "":
		"dark":
			found = found.darkened(0.22)
		"deep":
			found = found.darkened(0.55)
		"light":
			found = found.lightened(0.22)
		"straw":
			found = found.lerp(Color(String(_constant["lamplight"])), 0.34)
		"warm":
			found = found.lerp(Color(String(_constant["clothes_warm"])), 0.25)
	return found
