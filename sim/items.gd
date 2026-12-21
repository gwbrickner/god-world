extends RefCounted
## What there is to gather, carry and store, from content/items/.

const Content := preload("res://content.gd")

static var _all: Dictionary[String, Dictionary] = {}


## How many of it one villager carries in one trip.
static func carry(id: String) -> int:
	return int(_item(id)["carry"])


## For example "1 log" or "4 logs".
static func count_text(id: String, count: int) -> String:
	return "%d %s" % [count, _item(id)["label" if count == 1 else "plural"]]


static func _item(id: String) -> Dictionary:
	if _all.is_empty():
		for content in Content.load_all("items"):
			_all[content["id"]] = content
	return _all[id]
