extends RefCounted
## How a new world begins (#385, decision 0063): the files in content/starts/. A world keeps the id
## of its start in its save. So after a restart it only gets places that its own start has, and a
## village that began on the beach doesn't find three houses the next morning.

const Content := preload("res://content.gd")

const FOLDER := "starts"

## The one with houses, a store and a well. Saves from before #385 have it too.
const VILLAGE := "village"

static var _kept := {}  # id -> what's in the file


static func exists(id: String, content_dir := Content.default_dir()) -> bool:
	return id in ids(content_dir)


static func ids(content_dir := Content.default_dir()) -> Array:
	return Content.load_all_if_any(FOLDER, content_dir).map(
		func(start: Dictionary) -> String: return start["id"]
	)


## Every place that this start has, in id order. Content without any starts has only one: all of
## them. A start that nobody knows has none, or a world from the beach would find houses there one
## morning, only because a file is missing.
static func places(id: String, content_dir := Content.default_dir()) -> Array[Dictionary]:
	var all := Content.load_all("places", content_dir)
	if ids(content_dir).is_empty():
		return all
	if not exists(id, content_dir):
		return []
	var start := Content.load_object(FOLDER, id, content_dir)
	return all.filter(func(place: Dictionary) -> bool: return place["id"] in start["places"])


## The id of the place where everybody sleeps at first, or "".
static func shelter(id: String, content_dir := Content.default_dir()) -> String:
	if not exists(id, content_dir):
		return ""
	return Content.load_object(FOLDER, id, content_dir).get("shelter", {}).get("place", "")


## What they have on the first morning: place id -> item -> how many. The village's is
## `starting_stock` in the config, as before.
static func stock(id: String, content_dir := Content.default_dir()) -> Dictionary:
	var start := Content.load_object(FOLDER, id, content_dir)
	return {start["stock"]["place"]: start["stock"]["items"]}


## The buildings that this start may build one time without knowing how.
static func once(id: String) -> Array:
	return _all().get(id, {}).get("once", [])


## Those of any start. Nobody else can build them.
static func once_only() -> Array:
	var found := []
	for start: Dictionary in _all().values():
		found.append_array(start.get("once", []))
	return found


## Whether a place has another name in this start, as the well does while it's a campfire.
static func has_other_name(id: String, place_id: String) -> bool:
	return place_id in _all().get(id, {}).get("names", {})


## What a place looks like in this start if not like itself, or "".
static func looks_like(id: String, place_id: String) -> String:
	return _all().get(id, {}).get("looks", {}).get(place_id, "")


## Asked for all the time, so they're read once.
static func _all() -> Dictionary:
	if _kept.is_empty():
		for start: Dictionary in Content.load_all_if_any(FOLDER):
			_kept[start["id"]] = start
	return _kept
