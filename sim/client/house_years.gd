extends RefCounted
## Homes show their years (#445). A new one is clean. After some years it has its first cracks, and
## then moss and ivy grow up on it, from the ground to the ridge. One where nobody lives any more
## has boards over its windows. And while a family has theirs rebuilt, one sees how far that is
## (#535). The looks are the artist's: each lies over the home with the same number.

const Calendar := preload("res://calendar.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const ViewModel := preload("res://client/view_model.gd")

const AGE := "house_age"
const REBUILD := "house_rebuild"
const WORN := "worn"
const OLD := "old"
const EMPTY := "empty"
const FLOWERS := "flowers"
## A third of the work each.
const REBUILDS: Array[String] = ["begun", "half", "nearly"]

## Clean until the first, and as old as it gets from the second on, in years of the game. Lead's
## placeholders.
const CLEAN_FOR := 3.0
const OLD_FROM := 12.0
## The moss grows in so many steps.
const STEPS := 30
## The boards are there once this much of it has fallen apart: about ten days without anybody.
const EMPTY_FROM := 0.08

var _over: Dictionary[String, PlacedModel] = {}  # place id -> what lies over its home
var _drawn := {}  # place id -> [the home, which model lies over it, its state, how much of it]


## With each snapshot, and when places are new. `shapes` is what's drawn for each place.
func show(model: ViewModel, shapes: Dictionary, library: ModelLibrary) -> void:
	for id: String in _drawn.keys():
		if id not in shapes:
			_drawn.erase(id)
			_over.erase(id)
	for place: Dictionary in model.places:
		var home := shapes.get(place["id"]) as PlacedModel
		if home != null and "since" in place and ModelLibrary.is_house(place):
			_show_one(home, place, model, library)


func _show_one(
	home: PlacedModel, place: Dictionary, model: ViewModel, library: ModelLibrary
) -> void:
	var id: String = place["id"]
	var years := years_of(place, model.tick)
	var now: Array = [home.get_instance_id()] + look_of(model.homes.get(id, {}), years)
	if _drawn.get(id) == now:
		return
	var before: Array = _drawn.get(id, [0, "", "", 0.0])
	_drawn[id] = now
	if before[0] != now[0]:
		_over.erase(id)  # it's another home now, and what lay over the last one went with it
	elif before[1] != now[1] and id in _over:
		_over[id].queue_free()
		_over.erase(id)
	if id not in _over and not now[1].is_empty():
		var over := library.make(now[1], place)
		if over != null:
			over.transform = Transform3D.IDENTITY  # it's part of the home
			home.add_child(over)
			_over[id] = over
	if id in _over:
		_over[id].show_state(now[2], now[3])
	home.show_part(WORN, now[1] != REBUILD and (now[2] == EMPTY or years >= CLEAN_FOR))
	if now[2] == EMPTY:
		home.show_part(FLOWERS, false)


## What lies over a home: [model, its state, how much of it from the ground up]. `about` is as in
## `houses`.
static func look_of(about: Dictionary, years: float) -> Array:
	if "rebuilding" in about:
		var done: float = about["rebuilding"]["progress"]
		return [REBUILD, REBUILDS[clampi(floori(done * 3.0), 0, 2)], 1.0]
	if about.get("decay", 0.0) >= EMPTY_FROM:
		return [AGE, EMPTY, 1.0]
	var moss := floorf(clampf(inverse_lerp(CLEAN_FOR, OLD_FROM, years), 0.0, 1.0) * STEPS)
	return ["", "", 0.0] if moss == 0.0 else [AGE, OLD, moss / STEPS]


## The flower boxes go when nobody waters them.
func is_empty(id: String) -> bool:
	return id in _drawn and _drawn[id][2] == EMPTY


static func years_of(place: Dictionary, tick: int) -> float:
	var minutes := maxf(tick - float(place["since"]), 0.0)
	return minutes / (Calendar.DAYS_PER_YEAR * Calendar.MINUTES_PER_DAY)
