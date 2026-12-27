extends RefCounted
## The big deposits, and what stands on them (#727): the quarry, the ore outcrop and the clay pit.
## Which building fits where is in the content that comes with the app: `node` on a place, and the
## same word in `on_node` on a building.

const Content := preload("res://content.gd")
const ViewModel := preload("res://client/view_model.gd")

## A building stands right on its deposit, no farther off than this, in metres.
const SAME_SPOT := 1.0

## Content id -> what it is, only those with a deposit's word.
var places := {}
var buildings := {}
## Skill id -> its name.
var skills := {}


static func read() -> RefCounted:
	var found: RefCounted = new()
	for place: Dictionary in Content.load_all_if_any("places"):
		if "node" in place:
			found.places[place["id"]] = place
	for building: Dictionary in Content.load_all_if_any("buildings"):
		if "on_node" in building:
			found.buildings[building["id"]] = building
	for tech: Dictionary in Content.load_all_if_any("techs"):
		found.skills[tech["id"]] = tech["label"]
	return found


## The deposit that he means with a place: itself, or the one under a building. "" for any other.
func under(id: String, model: ViewModel) -> String:
	if id in places:
		return id
	for thing: Dictionary in model.places + model.projects:
		if thing["id"] == id and thing.get("building", "") in buildings:
			return nearest(thing, model)
	return ""


func nearest(thing: Dictionary, model: ViewModel) -> String:
	for place: Dictionary in model.places:
		var off := Vector2(place["x"] - thing["x"], place["z"] - thing["z"])
		if place["id"] in places and off.length() <= SAME_SPOT:
			return place["id"]
	return ""


## The buildings that a deposit can have.
func fitting(deposit: String) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for building: Dictionary in buildings.values():
		if building["on_node"] == places[deposit]["node"]:
			found.append(building)
	return found


## What stands on it already or is being built there: its entry in the message, or {}.
func on_it(deposit: String, model: ViewModel) -> Dictionary:
	for thing: Dictionary in model.places + model.projects:
		if thing.get("building", "") in buildings and nearest(thing, model) == deposit:
			return thing
	return {}
