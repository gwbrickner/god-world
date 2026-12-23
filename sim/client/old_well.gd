extends RefCounted
## The village's well remembers (#533): its rim wears down with the years, and there's a small sign
## in the stones for every birth and wedding since the beginning. The look is the artist's
## (look/worn_well.gd). In a village it's the well in the middle. People from a shipwreck have a
## fire there, and then it's the first well that they dig.

const DaysAfter := preload("res://client/days_after.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const Shipwreck := preload("res://client/shipwreck.gd")
const ViewModel := preload("res://client/view_model.gd")
const WornWell := preload("res://client/look/worn_well.gd")

const WELL := "well"
const DUG := "dug_well"
const FIRST := "first"
## How finely one looks along a line from the camera for a sign, in metres.
const STEP := 0.03

var _well: PlacedModel
var _has_well := false  # a well that's gone looks just like none
var _worn: WornWell
var _signs := []  # the entries of the history that the signs are for, oldest first
var _shown := []


## Which place is the village's well, or "" while there's none.
static func find(model: ViewModel, shapes: Dictionary) -> String:
	if shapes.get(WELL) is PlacedModel and not Shipwreck.is_campfire(shapes[WELL]):
		return WELL
	var dug := {}
	for place: Dictionary in model.places:
		if place.get("building", "") == DUG and shapes.get(place["id"]) is PlacedModel:
			dug[place["id"]] = true
	for entry: Dictionary in model.history:
		if entry["kind"] == FIRST and entry.get("where", "") in dug:
			return entry["where"]
	return ""


## The year from which its rim wears down: the first one, or the one when they dug it.
static func _first_year(id: String, model: ViewModel) -> int:
	for entry: Dictionary in model.history:
		if entry["kind"] == FIRST and entry.get("where", "") == id:
			return DaysAfter.year_in(entry["date"])
	return 1


## Once a frame. It waits for the whole history, or the signs would change their places.
func go(model: ViewModel, shapes: Dictionary, library: ModelLibrary) -> void:
	var year := DaysAfter.year_in(model.time_text)
	var now := [model.world_id, model.static_version, model.history.size(), year]
	now.append(model.is_history_whole)
	if now == _shown and (not _has_well or is_instance_valid(_well)):
		return
	_shown = now
	var id := find(model, shapes) if model.is_history_whole and library.people() != null else ""
	_has_well = not id.is_empty()
	if not _has_well:
		return
	if not is_instance_valid(_well) or _well != shapes[id]:
		_well = shapes[id]
		_worn = WornWell.new(library.model_set(), _well)
		_well.add_child(_worn)
	_signs = model.history.filter(
		func(entry: Dictionary) -> bool: return entry["kind"] in WornWell.SIGNS
	)
	_worn.show_signs(_signs.map(func(entry: Dictionary) -> String: return entry["kind"]))
	_worn.show_years(year - _first_year(id, model))


## What the sign says that a line from the camera hits first, like "Elsie was born, spring day 3,
## year 2", or "".
func sign_on_line(from: Vector3, direction: Vector3) -> String:
	if shape() == null or _signs.is_empty():
		return ""
	var back := _well.global_transform.affine_inverse()
	var here := back * from
	var way := (back.basis * direction).normalized()
	var box := _well.size()
	var entry: Variant = box.intersects_ray(here, way)
	if entry == null:
		return ""
	for i in ceili(box.size.length() / STEP):
		var number := _worn.sign_at((entry as Vector3) + way * STEP * i)
		if number >= 0 and number < _signs.size():
			return "%s, %s" % [_signs[number]["text"], _signs[number]["date"]]
	return ""


## The place whose well it is, or null.
func shape() -> PlacedModel:
	return _well if _has_well and is_instance_valid(_well) else null
