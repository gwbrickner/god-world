extends "res://entity.gd"
## A named place on the island with a solid round footprint, from
## content/places/. Positions are meters from the island center (x, z).

var label := ""
var position := Vector2.ZERO
var radius := 0.0

## Activities villagers can do here, such as "eat" or "sleep".
var provides: Array[String] = []


func setup(content: Dictionary) -> void:
	label = content["label"]
	position = Vector2(content["x"], content["z"])
	radius = content["radius"]
	provides.assign(content["provides"])


func save_state() -> Dictionary:
	return {
		"label": label,
		"x": position.x,
		"z": position.y,
		"radius": radius,
		"provides": provides,
	}


func load_state(state: Dictionary) -> void:
	setup(state)
