extends RefCounted
## How a new world begins (#385, decision 0063): the files in content/starts/. A world keeps the id
## of its start in its save. So after a restart it only gets places that its own start has, and a
## village that began on the beach doesn't find three houses the next morning.

const Content := preload("res://content.gd")

const FOLDER := "starts"

## The one with houses, a store and a well. Saves from before #385 have it too.
const VILLAGE := "village"


static func exists(id: String, content_dir := Content.default_dir()) -> bool:
	return id in ids(content_dir)


static func ids(content_dir := Content.default_dir()) -> Array:
	return Content.load_all_if_any(FOLDER, content_dir).map(
		func(start: Dictionary) -> String: return start["id"]
	)


## Every place that this start has, in id order. Content without starts has only one: all of them.
static func places(id: String, content_dir := Content.default_dir()) -> Array[Dictionary]:
	var all := Content.load_all("places", content_dir)
	if not exists(id, content_dir):
		return all
	var start := Content.load_object(FOLDER, id, content_dir)
	return all.filter(func(place: Dictionary) -> bool: return place["id"] in start["places"])


## What they have on the first morning: place id -> item -> how many. The village's is
## `starting_stock` in the config, as before.
static func stock(id: String, content_dir := Content.default_dir()) -> Dictionary:
	var start := Content.load_object(FOLDER, id, content_dir)
	return {start["stock"]["place"]: start["stock"]["items"]}
