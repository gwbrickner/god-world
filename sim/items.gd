extends RefCounted
## What there is to gather, carry and store, from content/items/.

const Content := preload("res://content.gd")

static var _all: Dictionary[String, Dictionary] = {}
static var _foods: Array[String] = []


## How many of it one villager carries in one trip.
static func carry(id: String) -> int:
	return int(_item(id)["carry"])


## For example "1 log" or "4 logs".
static func count_text(id: String, count: int) -> String:
	return "%d %s" % [count, _item(id)["label" if count == 1 else "plural"]]


## For example "tools".
static func plural(id: String) -> String:
	return _item(id)["plural"]


## How much hunger eating one refills. 0 for what isn't food.
static func food(id: String) -> float:
	return _item(id).get("food", 0.0)


## The ids of everything that's food.
static func foods() -> Array:
	_load()
	return _foods


static func _item(id: String) -> Dictionary:
	_load()
	return _all[id]


static func _load() -> void:
	if not _all.is_empty():
		return
	for content in Content.load_all("items"):
		_all[content["id"]] = content
		if content.get("food", 0.0) > 0.0:
			_foods.append(content["id"])
