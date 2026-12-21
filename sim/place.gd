extends "res://entity.gd"
## A named place on the island with a solid round footprint, from
## content/places/. Positions are meters from the island center (x, z).

var label := ""
var position := Vector2.ZERO
var radius := 0.0

## Activities villagers can do here, such as "eat" or "sleep".
var provides: Array[String] = []

## Whether villagers keep goods here.
var is_store := false

## Item id -> how many are here. Change it through stores.gd only.
var stock: Dictionary[String, int] = {}


func setup(content: Dictionary) -> void:
	label = content["label"]
	position = Vector2(content["x"], content["z"])
	radius = content["radius"]
	provides.assign(content["provides"])
	is_store = content.get("stores", false)


func save_state() -> Dictionary:
	return {
		"label": label,
		"x": position.x,
		"z": position.y,
		"radius": radius,
		"provides": provides,
		"stores": is_store,
		"stock": stock,
	}


func load_state(state: Dictionary) -> void:
	setup(state)
	stock.clear()
	for item: String in state.get("stock", {}):  # new in #186
		stock[item] = int(state["stock"][item])
